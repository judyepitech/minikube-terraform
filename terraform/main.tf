terraform {
  required_providers {
    minikube = {
      source  = "scott-the-programmer/minikube"
      version = "~> 0.3"
    }
  }
}

provider "minikube" {
  kubernetes_version = "v1.28.3"
}

resource "minikube_cluster" "laravel" {
  cluster_name = "laravel-cluster"
  driver       = "docker"
  cpus         = 4
  memory       = "8192mb"
  disk_size    = "20g"
  nodes        = 1
  
  addons = [
    "default-storageclass",
    "storage-provisioner",
    "metrics-server",
    "ingress",
    "ingress-dns"
  ]
}

output "cluster_name" {
  value = minikube_cluster.laravel.cluster_name
}