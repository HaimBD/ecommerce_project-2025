# Ecommerce project 2025

This project is for the Cloud Architect course 2025 

## What the terraform directory includes:
- **VPC** That holds a VPC with 2 public subnets and 2 private subnets, an IGW and security groups.
- **EKS** A standard EKS cluster with the following add-ons:
- CoreDNS for dns services
- AWS cloud management for communication with AWS resources
- EBS for creating EBS for persistent volume
- **RDS Postgres** A private level database for storing order details
- **Kinesis Data Stream** (+ **Firehose** to S3) Datastream for sending information quickly from app to Opensearch, database and kinesis firehose for file level backup in S3
- **S3** buckets S3 bucket for storing order details on an on-demand file level backup
- **OpenSearch** endpoint Opensearch for quick search engine functionality.
- **ALB / Ingress** The only resource that is internet facing in this project is the ALB for accepting HTTP/S queries that are redirected to the app pods in the EKS cluster via an ingress both between the ALB to teh EKS and another ingress cluster level that detects the query and hostname and redirects it to the deployment
- **IAM roles** IAM roles between resources like from kinesis firehose to the S3 for data dump.



## Quickstart (aws)
1. Install **Terraform** (>= 1.6), **AWS CLI**, and (if using EKS) **kubectl** + **helm**.
2. Set AWS creds:
   A. aws configure
   Enter the Access key and secret key
   For region type the relevant region name and for output type json 
3. Init, plan, apply:

   terraform init
   terraform plan 
   terraform apply


When EKS is up, grab kubeconfig:
```bash
aws eks update-kubeconfig --name <your-cluster-name> --region <region>
kubectl get nodes
```

(If you're using Helm charts for apps, deploy them after the cluster comes up.)


## Deploying apps (super quick)
If you deploy apps to EKS with Helm:
```bash
helm upgrade --install orders-api ./helm/orders-api -n orders --create-namespace
```
Make sure the service/ingress annotations match the ALB controller, otherwise the load balancer sits in **Pending**.

## Destroy (careful)
```bash
terraform destroy
```
This will try to remove **everything**. If something is stuck (e.g. ELB), check AWS console and kill drifters, then re-run destroy.
## Note:
Regarding the destroy. I could not find a fix to the order of destruction.
For example, I ran destroy and the terraform tried to destroy the subnets first despite still in use by both ALB and EKS.
I suggest either deleting the ALB and EKS manually for find them using terraform state list and run the terraform destroy -target "Name of either ALB or EKS resource"


