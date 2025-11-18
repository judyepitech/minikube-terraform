#!/bin/bash

# Script d'orchestration du déploiement TerraCloud
# Usage: ./deploy.sh [setup|deploy|destroy|status]

set -e

# Couleurs pour l'affichage
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NAMESPACE="terracloud"
APP_NAME="laravel-app"

# Fonctions utilitaires
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Vérifier les prérequis
check_prerequisites() {
    log_info "Vérification des prérequis..."
    
    local missing_tools=()
    
    if ! command -v docker &> /dev/null; then
        missing_tools+=("docker")
    fi
    
    if ! command -v minikube &> /dev/null; then
        missing_tools+=("minikube")
    fi
    
    if ! command -v kubectl &> /dev/null; then
        missing_tools+=("kubectl")
    fi
    
    if ! command -v terraform &> /dev/null; then
        missing_tools+=("terraform")
    fi
    
    if ! command -v ansible-playbook &> /dev/null; then
        missing_tools+=("ansible")
    fi
    
    if [ ${#missing_tools[@]} -ne 0 ]; then
        log_error "Outils manquants: ${missing_tools[*]}"
        log_info "Installez les outils manquants avant de continuer."
        exit 1
    fi
    
    log_success "Tous les prérequis sont installés ✓"
}

# Setup initial du cluster
setup_cluster() {
    log_info "=== SETUP DU CLUSTER KUBERNETES ==="
    
    check_prerequisites
    
    # Terraform
    log_info "Initialisation de Terraform..."
    cd "${PROJECT_ROOT}/terraform"
    terraform init
    
    log_info "Application de la configuration Terraform..."
    terraform apply -auto-approve
    
    log_success "Cluster Kubernetes créé avec Terraform ✓"
    
    # Ansible
    log_info "Configuration du cluster avec Ansible..."
    cd "${PROJECT_ROOT}/ansible"
    ansible-playbook -i inventory/hosts.yml playbooks/setup-cluster.yml
    
    log_success "Configuration du cluster terminée ✓"
    
    # Afficher les informations
    display_cluster_info
}

# Déployer l'application
deploy_app() {
    log_info "=== DÉPLOIEMENT DE L'APPLICATION ==="
    
    # Vérifier que le cluster existe
    if ! minikube status &> /dev/null; then
        log_error "Le cluster Minikube n'est pas actif. Exécutez d'abord: ./deploy.sh setup"
        exit 1
    fi
    
    # Construire et déployer avec Ansible
    log_info "Déploiement avec Ansible..."
    cd "${PROJECT_ROOT}/ansible"
    ansible-playbook -i inventory/hosts.yml playbooks/deploy-app.yml
    
    log_success "Application déployée avec succès ✓"
    
    # Afficher les informations d'accès
    display_app_info
}

# Détruire l'infrastructure
destroy_cluster() {
    log_warning "=== DESTRUCTION DU CLUSTER ==="
    
    read -p "Êtes-vous sûr de vouloir détruire le cluster ? (yes/no): " confirmation
    
    if [ "$confirmation" != "yes" ]; then
        log_info "Destruction annulée."
        exit 0
    fi
    
    log_info "Suppression des ressources Kubernetes..."
    kubectl delete namespace ${NAMESPACE} --ignore-not-found=true
    
    log_info "Destruction du cluster avec Terraform..."
    cd "${PROJECT_ROOT}/terraform"
    terraform destroy -auto-approve
    
    log_success "Cluster détruit ✓"
}

# Afficher le statut
display_status() {
    log_info "=== STATUT DU SYSTÈME ==="
    
    echo ""
    log_info "Docker:"
    docker version --format 'Version: {{.Client.Version}}'
    
    echo ""
    log_info "Minikube:"
    minikube status || log_warning "Minikube n'est pas démarré"
    
    echo ""
    log_info "Cluster Kubernetes:"
    kubectl cluster-info || log_warning "Cluster non accessible"
    
    echo ""
    log_info "Namespaces:"
    kubectl get namespaces | grep -E "NAME|${NAMESPACE}" || echo "Namespace ${NAMESPACE} non trouvé"
    
    if kubectl get namespace ${NAMESPACE} &> /dev/null; then
        echo ""
        log_info "Ressources dans ${NAMESPACE}:"
        kubectl get all -n ${NAMESPACE}
        
        echo ""
        log_info "Ingress:"
        kubectl get ingress -n ${NAMESPACE}
    fi
}

# Afficher les informations du cluster
display_cluster_info() {
    local minikube_ip=$(minikube ip 2>/dev/null || echo "N/A")
    
    echo ""
    echo "============================================"
    log_success "CLUSTER KUBERNETES PRÊT"
    echo "============================================"
    echo "Nom du cluster: terracloud-cluster"
    echo "Namespace: ${NAMESPACE}"
    echo "IP Minikube: ${minikube_ip}"
    echo ""
    echo "Prochaine étape:"
    echo "  ./deploy.sh deploy"
    echo "============================================"
}

# Afficher les informations d'accès à l'application
display_app_info() {
    local minikube_ip=$(minikube ip 2>/dev/null || echo "N/A")
    
    echo ""
    echo "============================================"
    log_success "APPLICATION DÉPLOYÉE"
    echo "============================================"
    echo "Namespace: ${NAMESPACE}"
    echo "IP Minikube: ${minikube_ip}"
    echo ""
    echo "Pour accéder à l'application:"
    echo ""
    echo "1. Ajoutez à /etc/hosts:"
    echo "   ${GREEN}echo '${minikube_ip} terracloud.local' | sudo tee -a /etc/hosts${NC}"
    echo ""
    echo "2. Ouvrez dans votre navigateur:"
    echo "   ${GREEN}http://terracloud.local${NC}"
    echo ""
    echo "Commandes utiles:"
    echo "  - Voir les logs: kubectl logs -f deployment/app -n ${NAMESPACE}"
    echo "  - Voir les pods: kubectl get pods -n ${NAMESPACE}"
    echo "  - Accéder au pod: kubectl exec -it deployment/app -n ${NAMESPACE} -- bash"
    echo "  - Voir le statut: ./deploy.sh status"
    echo "============================================"
}

# Afficher l'aide
show_help() {
    echo "Usage: ./deploy.sh [command]"
    echo ""
    echo "Commands:"
    echo "  setup    - Créer le cluster Kubernetes avec Terraform et Ansible"
    echo "  deploy   - Déployer l'application Laravel sur le cluster"
    echo "  destroy  - Détruire complètement le cluster"
    echo "  status   - Afficher le statut du système"
    echo "  help     - Afficher cette aide"
    echo ""
    echo "Exemple de workflow complet:"
    echo "  ./deploy.sh setup    # Créer l'infrastructure"
    echo "  ./deploy.sh deploy   # Déployer l'application"
    echo "  ./deploy.sh status   # Vérifier le statut"
}

# Main
main() {
    case "${1:-help}" in
        setup)
            setup_cluster
            ;;
        deploy)
            deploy_app
            ;;
        destroy)
            destroy_cluster
            ;;
        status)
            display_status
            ;;
        help|--help|-h)
            show_help
            ;;
        *)
            log_error "Commande inconnue: $1"
            echo ""
            show_help
            exit 1
            ;;
    esac
}

main "$@"