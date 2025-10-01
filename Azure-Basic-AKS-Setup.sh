# =================================
# Initialise variables setup
# =================================
# User: cloud_user_p_8a257a4a@realhandsonlabs.com
# Pass: w9n*7bg-
MyUserID='8a257a4a'
AppID='eff9939d-b1e7-444d-a3b3-ef4f60f8856f'
AppSecret='dCd8Q~n45fTBcxgr6YZYSrTJlvOGx3.pRnn2HbNd'


#az login --use-device-code
MyRGNumber='3f39b98a'

#MyLocation='WestUS'
MyLocation='EastUS'
#MyLocation='SouthCentralUS'

Subscription='2213e8b1-dbc7-4d54-8aff-b5e315df5e5b'
TenantID='84f1e4ea-8554-43e1-8709-f0b8589ea118'
email='cloud_user_p_'$MyUserID'@realhandsonlabs.com'
# ---------------------------------
# Static Variables
# ---------------------------------

MyResourceGroup='1-'$MyRGNumber'-playground-sandbox'

az config set extension.use_dynamic_install=yes_without_prompt

# ---------------------------------
#
# VM Password
#
# --------------------------------
BasePassword="*7@#sj6H"
Password=$BasePassword$BasePassword

echo $Password

# *7@#sj6H*7@#sj6H
# =================================
# Environment setup
# =================================
# 
# Builds the following:
#   1x VNET
#   1x Bastion
#   1x VM (standard_B2s)
#
# ---------------------------------

vnet1='UserNet'

# ---------------------------------
#
# Azure VNET create - UseNet
#
# --------------------------------

az network vnet create \
    --resource-group $MyResourceGroup \
    --name $vnet1 \
    --address-prefixes 10.0.0.0/16 192.168.0.0/24

az network vnet subnet create \
    --resource-group $MyResourceGroup \
    --vnet-name $vnet1 \
    --name default \
    --address-prefixes 10.0.0.0/24

az network vnet subnet create \
    --resource-group $MyResourceGroup \
    --vnet-name $vnet1 \
    --name $vnet1-Unrouteable \
    --address-prefixes 192.168.0.0/24

# ---------------------------------
#
# Azure Container Registry - Standard public
#
# Admin required for AML Workspaces
# --------------------------------

az acr create \
    --name mytestacr000001 \
    --resource-group $MyResourceGroup \
    --sku Premium \
    --admin-enabled true



# ---------------------------------
#
# Azure Key Vault 
# 
# Increment the number before running
#
# --------------------------------

AzAKVIncrementer=$MyRGNumber
AKVName='mytestakv'${AzAKVIncrementer}
echo $AKVName

az keyvault create \
    --name $AKVName \
    --resource-group $MyResourceGroup \
    --sku standard \
    --enable-rbac-authorization false

# ---------------------------------
#
# Azure Key Vault - Create key + secret + certificate
#
# --------------------------------

az keyvault key create \
    --vault-name $AKVName \
    --name myKey \
    --protection software

az keyvault secret set \
    --vault-name $AKVName \
    --name mySecret \
    --value "SuperSecretValue123"

az keyvault certificate create \
  --vault-name $AKVName \
  --name myCert \
  --policy "$(az keyvault certificate get-default-policy)"

# Get the target AKV
objectId=$(az ad sp show \
    --id $AppID \
    --query '[id]' \
    --output tsv)

#az keyvault set-policy \
#    --name $AKVName \
#    --object-id $objectId \
#    --secret-permissions all \
#    --key-permissions all \
#    --certificate-permissions all

# ---------------------------------
#
# Azure Storage Account
#
# --------------------------------

az storage account create \
    --name myteststg001 \
    --resource-group $MyResourceGroup \
    --access-tier Hot \
    --kind StorageV2 \
    --sku Standard_LRS \
    --allow-shared-key-access true \
    --default-action Allow \
    --enable-hierarchical-namespace false \
    --https-only true \
    --public-network-access Enabled \
    --publish-microsoft-endpoints true \
    --routing-choice MicrosoftRouting \
    --allow-shared-key-access true \
    --bypass AzureServices \
    --min-tls-version TLS1_2

ACCOUNT_KEY=$(az storage account keys list \
  --resource-group $MyResourceGroup \
  --account-name myteststg001 \
  --query "[0].value" -o tsv)

az storage share create \
  --name mysharedrive \
  --account-name myteststg001 \
  --account-key $ACCOUNT_KEY

az storage container create \
  --name mycontainer \
  --account-name myteststg001 \
  --account-key $ACCOUNT_KEY

# =================================
# Environment setup
# =================================
# 
# Builds the following:
#   1x AKS (Cilium + Istio)
#
# Deploy using Standard D2s v3 and up to 3 clusters
# ---------------------------------

AKSClusterName="aksclustertest1235"

# ---------------------------------
#
# Azure Kubernetes Service (with cilium)
#
# --------------------------------
az extension add -n aks-preview

az aks create \
    --name $AKSClusterName \
    --resource-group $MyResourceGroup \
    --node-vm-size Standard_D2s_v3 \
    --nodepool-name systempool \
    --node-count 3 \
    --network-plugin azure \
    --network-plugin-mode overlay \
    --network-dataplane cilium \
    --service-cidr 192.168.0.0/16 \
    --pod-cidr 172.16.0.0/16 \
    --dns-service-ip 192.168.0.10 \
    --generate-ssh-keys \
    --enable-managed-identity

az aks nodepool update \
    --cluster-name $AKSClusterName \
    --resource-group $MyResourceGroup \
    --name systempool \
    --node-taints CriticalAddonsOnly=true:NoSchedule \
    --labels group=system


# ---------------------------------
#
# Azure Kubernetes Service - Management Pool
#
# --------------------------------
#CREATES NODE POOL : MGTPOOL
az aks nodepool add \
    --resource-group $MyResourceGroup \
    --cluster-name $AKSClusterName \
    --name mgtpool \
    --node-vm-size Standard_D2s_v3 \
    --node-count 3 \
    --node-taints "team=management:NoSchedule" \
    --labels team=management

#az aks nodepool list --resource-group $MyResourceGroup --cluster-name $AKSClusterName
#kubectl describe node aks-mgtpool-35715095-vmss000000

# ---------------------------------
#
# Azure Kubernetes Service - User Pool
#
# --------------------------------

#CREATES NODE POOL : USERPOOL
#az aks nodepool add \
#    --resource-group $MyResourceGroup \
#    --cluster-name $AKSClusterName \
#    --name userpool \
#    --node-vm-size Standard_D2s_v3 \
#    --node-count 3 \
#    --node-taints "team=application:NoSchedule" \
#    --labels team=application

# ---------------------------------
#
# Azure Kubernetes Service - Istio components
#
# --------------------------------


#ENABLES ISTIO SERVICE MESH
az aks mesh enable \
    --name $AKSClusterName \
    --resource-group $MyResourceGroup \
    --revision asm-1-24

#ENABLES ISTIO SERVICE MESH - INGRESS GATEWAY
az aks mesh enable-ingress-gateway \
    --name $AKSClusterName \
    --resource-group $MyResourceGroup \
    --ingress-gateway-type internal

#ENABLES ISTIO SERVICE MESH - INGRESS GATEWAY
az aks mesh enable-ingress-gateway \
    --name $AKSClusterName \
    --resource-group $MyResourceGroup \
    --ingress-gateway-type external

# ---------------------------------
#
# Azure Kubernetes Service - Istio External Gateway - DO NOT RUN!
#
# --------------------------------


# 1. Enable Static Egress Gateway on the Cluster (installs the CRDs for external istio gateway)
#az aks update \
#  --name $AKSClusterName \
#  --resource-group $MyResourceGroup \
#  --enable-static-egress-gateway
#
# 2. Create a Gateway Node Pool
#az aks nodepool add \
#  --cluster-name $AKSClusterName \
#  --resource-group $MyResourceGroup \
#  --name istio-egress-gateway \
#  --mode gateway \
#  --node-count 3 \
#  --gateway-prefix-size 30  # e.g. 30
#
# 3a. Create a public IP Prefix
#az network public-ip prefix create \
#  --name my-egress-prefix \
#  --resource-group $MyResourceGroup \
#  --length 30 \
#  --location $MyLocation
#
#publicIPPrefixID=$(az network public-ip prefix show \
#  --name my-egress-prefix \
#  --resource-group $MyResourceGroup \
#  --query id --output tsv)
#
#
# 3b. Create a StaticGatewayConfiguration Resource
#kubectl apply -f - <<EOF
#apiVersion: egressgateway.kubernetes.azure.com/v1alpha1
#kind: StaticGatewayConfiguration
#metadata:
#  name: istio-egress-gw
#  namespace: aks-istio-egress
#spec:
#  gatewayNodepoolName: istio-egress-gateway
#  publicIpPrefixId: $publicIPPrefixID
#EOF
#
# 4. Enable Istio Egress Gateway
#az aks mesh enable-egress-gateway \
#  --name $AKSClusterName \
#  --resource-group $MyResourceGroup \
#  --istio-egressgateway-name aks-istio-egress-gateway \
#  --istio-egressgateway-namespace aks-istio-egress \
#  --gateway-configuration-name istio-egress-gw
#
#
#
# ---------------------------------
#
# Azure Kubernetes Service - login
#
# --------------------------------
# Log into AKS Cluster
AKSClusterName="aksclustertest1235"
az aks get-credentials --resource-group $MyResourceGroup --name $AKSClusterName

#======================================================================
# Install IstioCLI (Open Source) onto jumphost
#======================================================================

# Install IstioCLI onto jumphost
# curl -L https://istio.io/downloadIstio | sh -
# cd istio-1.27.0
# export PATH=$PWD/bin:$PATH
# istioctl version

#======================================================================
# Install Istio (Open Source) - Side Car Mode
#======================================================================

# Install Istio (Open Source) on AKS Cluster
helm install istio-base istio/base -n istio-system --set defaultRevision=default --create-namespace

#Check Istio Installation
helm ls -n istio-system

# Install Istio Dicovery
helm install istiod istio/istiod -n istio-system --wait

#Create Istio ingress gateway Namespace (Multiple ingress GWs can be created)
namespaceNameInternal="app-istio-ingress-internal"
namespaceNameExternal="app-istio-ingress-external"
kubectl create namespace $namespaceNameInternal
kubectl label namespace $namespaceNameInternal istio-injection=enabled
kubectl create namespace $namespaceNameExternal
kubectl label namespace $namespaceNameExternal istio-injection=enabled
#Install an ingress gateway (Public IP)
helm install $namespaceNameExternal istio/gateway -n $namespaceNameExternal --wait
#Install an ingress gateway (Private IP)
kubectl apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: $namespaceNameInternal
  namespace: $namespaceNameInternal
  annotations:
    service.beta.kubernetes.io/azure-load-balancer-internal: "true"
spec:
  type: LoadBalancer
  selector:
    istio: ingressgateway
  ports:
    - name: http
      port: 80
      targetPort: 8080
    - name: https
      port: 443
      targetPort: 8443
EOF


#Create Istio egress gateway Namespace
namespaceNameInternal="app-istio-egress-internal"
namespaceNameExternal="app-istio-egress-external"
kubectl create namespace $namespaceNameInternal
kubectl label namespace $namespaceNameInternal istio-injection=enabled
kubectl create namespace $namespaceNameExternal
kubectl label namespace $namespaceNameExternal istio-injection=enabled
#Install an egress gateway (Public IP)
helm install $namespaceNameExternal istio/gateway -n $namespaceNameExternal --wait
#Install an egress gateway (Private IP)
kubectl apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: $namespaceNameExternal
  namespace: $namespaceNameInternal
  annotations:
    service.beta.kubernetes.io/azure-load-balancer-internal: "true"
spec:
  type: LoadBalancer
  selector:
    istio: egressgateway
  ports:
    - name: http
      port: 80
      targetPort: 8080
    - name: https
      port: 443
      targetPort: 8443
EOF


# Locate the loadbalancer tied to the hello world web
kubectl get svc --all-namespaces | grep LoadBalancer

# ---------------------------------
#
# Azure Kubernetes Service - Istio pod to pod mTLS using Istio (Open Source)
#
# --------------------------------
kubectl apply -f - <<EOF
apiVersion: security.istio.io/v1beta1
kind: PeerAuthentication
metadata:
  name: default
  namespace: istio-system  # This is the root namespace
spec:
  mtls:
    mode: STRICT
EOF

# ---------------------------------
#
# Azure Kubernetes Service - Istio egress to google using Istio (Open Source)
#
# --------------------------------

#Deploy an egress service via an egress gateway
kubectl apply -f - <<EOF
apiVersion: networking.istio.io/v1beta1
kind: ServiceEntry
metadata:
  name: google-com-au
  namespace: istio-system
spec:
  hosts:
    - google.com.au
  ports:
    - number: 443
      name: https
      protocol: TLS
  resolution: DNS
  location: MESH_EXTERNAL
---
apiVersion: networking.istio.io/v1beta1
kind: Gateway
metadata:
  name: google-egress-gateway
  namespace: istio-system
spec:
  selector:
    istio: egressgateway
  servers:
    - port:
        number: 443
        name: https
        protocol: TLS
      hosts:
        - google.com.au
      tls:
        mode: PASSTHROUGH
---
apiVersion: networking.istio.io/v1beta1
kind: VirtualService
metadata:
  name: route-google-through-egress
  namespace: istio-system
spec:
  hosts:
    - google.com.au
  gateways:
    - mesh
    - google-egress-gateway
  tls:
    - match:
        - port: 443
          sniHosts:
            - google.com.au
      route:
        - destination:
            host: google.com.au
            port:
              number: 443
EOF

#Deploy a sleep pod for testing
kubectl create namespace sleep
kubectl label namespace sleep istio-injection=enabled
kubectl apply -n sleep -f https://raw.githubusercontent.com/istio/istio/master/samples/sleep/sleep.yaml
kubectl get pods -n sleep

sleepPodName="sleep-868c754c4b-vkfz7"
#Test if shell works in the sleeper pod
kubectl exec -n sleep $sleepPodName -- /bin/sh
#Log into sleeper pod and start a shell
kubectl exec -it -n sleep $sleepPodName -- /bin/sh

#Test egress gateway
curl https://google.com.au
#Test internal pods with a running web service
curl http://hello-world-web.hello-world-web.svc.cluster.local

# ---------------------------------
#
# Azure Kubernetes Service - Istio pod to pod mTLS using Istio (MS Add-On)
#
# --------------------------------
kubectl apply -f - <<EOF
apiVersion: security.istio.io/v1beta1
kind: PeerAuthentication
metadata:
  name: default
  namespace: aks-istio-system  # This is the root namespace
spec:
  mtls:
    mode: STRICT
EOF

# ----------------------
#
# Azure Kubernetes Service - Istio - Label all Namespaces with Istio Injection and restart it.
#
# ----------------------

# Target label
LABEL_KEY="team"
LABEL_VALUE="management"

# Loop through matching namespaces
namespaces=$(kubectl get ns -l ${LABEL_KEY}=${LABEL_VALUE} -o jsonpath='{.items[*].metadata.name}')

for ns in $namespaces; do
  kubectl label namespace "$ns" istio-injection=enabled --overwrite
  echo "Restarting deployments in namespace: $ns"
  kubectl rollout restart deployment -n "$ns"
done

# Check if all namespaces have relevant Istio-injections
kubectl get namespace --show-labels | grep istio-injection


# ----------------------
#
# Azure Kubernetes Service - Istio - Apply default Istio L7 deny policy for all namespaces part of mesh
#
# ----------------------

LABEL_SELECTOR="istio-injection=enabled"  # or istio.io/rev for revision-based injection

for ns in $(kubectl get ns -l $LABEL_SELECTOR -o jsonpath='{.items[*].metadata.name}'); do
  echo "Applying default-deny to namespace: $ns"

#Default-deny AuthorizationPolicy (applies to all workloads)
kubectl apply -n "$ns" -f - <<EOF
apiVersion: security.istio.io/v1
kind: AuthorizationPolicy
metadata:
  name: allow-nothing
  namespace: $ns
spec: {}
EOF

done

# ---------------------------------
#
# Azure Kubernetes Service
#
# * Deploy local container image hello-world-web to hello-world-web namespace
#
# --------------------------------

#Get ACR access token
ACRAccessToken="$(az acr login -n mytestacr000001 --expose-token --query accessToken --output tsv)"
echo $ACRAccessToken
#Get ACR login server
ACRLoginServer="$(az acr login -n mytestacr000001 --expose-token --query loginServer --output tsv)"
echo $ACRLoginServer

#METHOD 1: Docker Login to ACR using https://learn.microsoft.com/en-us/azure/container-registry/container-registry-authentication?tabs=azure-cli#individual-login-with-microsoft-entra-id
sudo docker login $ACRLoginServer -u 00000000-0000-0000-0000-000000000000 -p $ACRAccessToken

ACRPassword="$(az acr credential show --name mytestacr000001 --query "passwords[0].value" -o tsv)"
echo $ACRPassword

#Docker tag hello-world container image
sudo docker tag hello-world-web $ACRLoginServer/samples/hello-world-web

#Docker push hello-world container image to ACR
sudo docker push $ACRLoginServer/samples/hello-world-web

#team="application"
team="management"


#create a new namespace then lable it with istio injection
kubectl create namespace hello-world-web
#kubectl delete namespace hello-world-web
#kubectl get namespace hello-world-web --show-labels
kubectl label namespace hello-world-web istio-injection=enabled
kubectl label namespace hello-world-web team=$team
kubectl label namespace hello-world-web app=hello-world-web
kubectl annotate namespace hello-world-web team=$team

#Use the access keys to create a Docker registry secret in hello-world namespace
kubectl create secret docker-registry acr-auth-web \
  --docker-server=mytestacr000001.azurecr.io \
  --docker-username=mytestacr000001 \
  --docker-password=$ACRPassword \
  --docker-email=$email \
  --namespace=hello-world-web

#Check secret in hello-world namespace
kubectl get secret acr-auth-web -n hello-world-web
# Check for AKV secret JSON Variables
kubectl get secret acr-auth-web -n hello-world-web -o yaml

#--------
# with aks-istio-system (Microsoft)
#--------
#Deploy into the target AKS Cluster to management node pool (with aks-istio)
kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: hello-world-web
  namespace: hello-world-web
  labels: 
    team: $team
    app: hello-world-web
spec:
  replicas: 2
  selector:
    matchLabels:
      app: hello-world-web
  template:
    metadata:
      labels:
        app: hello-world-web
    spec:
      tolerations:
        - key: "team"
          operator: "Equal"
          value: "$team"
          effect: "NoSchedule"
      containers:
        - name: hello-world-web
          image: mytestacr000001.azurecr.io/samples/hello-world-web:latest
          ports:
            - containerPort: 80
          imagePullPolicy: Always
      imagePullSecrets:
        - name: acr-auth-web
EOF

#Link Hello world deployment to the ISTIO ingress gateway (with aks-istio)
kubectl apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: hello-world-web
  namespace: hello-world-web
spec:
  selector:
    app: hello-world-web
  ports:
    - protocol: TCP
      port: 80
      targetPort: 80
---
apiVersion: networking.istio.io/v1beta1
kind: Gateway
metadata:
  name: helloworld-external-gateway
  namespace: hello-world-web
spec:
  selector:
    istio: aks-istio-ingressgateway-external
  servers:
    - port:
        number: 80
        name: http
        protocol: HTTP
      hosts:
        - "*"
---
apiVersion: networking.istio.io/v1beta1
kind: VirtualService
metadata:
  name: helloworld-vs-external
  namespace: hello-world-web
spec:
  hosts:
    - "*"
  gateways:
    - helloworld-external-gateway
  http:
    - match:
        - uri:
            prefix: /hello
      rewrite:
        uri: /
      route:
        - destination:
            host: hello-world-web.hello-world-web.svc.cluster.local
            port:
              number: 80
EOF


#Deploy into the target AKS Cluster to management node pool (with istio-opensource)
kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: hello-world-web
  namespace: hello-world-web
  labels: 
    team: $team
    app: hello-world-web
spec:
  replicas: 2
  selector:
    matchLabels:
      app: hello-world-web
  template:
    metadata:
      labels:
        app: hello-world-web
    spec:
      containers:
        - name: hello-world-web
          image: mytestacr000001.azurecr.io/samples/hello-world-web:latest
          ports:
            - containerPort: 80
          imagePullPolicy: Always
      imagePullSecrets:
        - name: acr-auth-web
EOF

#Link Hello world deployment to the ISTIO ingress gateway (with istio-opensource)
kubectl apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: hello-world-web
  namespace: hello-world-web
spec:
  selector:
    app: hello-world-web
  ports:
    - protocol: TCP
      port: 80
      targetPort: 80
---
apiVersion: networking.istio.io/v1beta1
kind: Gateway
metadata:
  name: helloworld-external-gateway
  namespace: hello-world-web
spec:
  selector:
    istio: $namespaceNameExternal  # Must match the label on the gateway pods in app2-istio-ingress
  servers:
    - port:
        number: 80
        name: http
        protocol: HTTP
      hosts:
        - "*"
---
apiVersion: networking.istio.io/v1beta1
kind: VirtualService
metadata:
  name: helloworld-vs-external
  namespace: hello-world-web
spec:
  hosts:
    - "*"
  gateways:
    - hello-world-web/helloworld-external-gateway  # Explicit namespace reference
  http:
    - match:
        - uri:
            prefix: /hello
      rewrite:
        uri: /
      route:
        - destination:
            host: hello-world-web.hello-world-web.svc.cluster.local
            port:
              number: 80
EOF

# Locate the loadbalancer tied to the hello world web
kubectl get svc --all-namespaces | grep LoadBalancer

# ---------------------------------
# Deploy external-secrets
# --------------------------------
namespaceName='external-secrets'

## UNINSTALL Helm chart for external-secrets on to target nodepool and namespace
#helm uninstall external-secrets --namespace $namespaceName

# Deploy Namespace for external-secrets
kubectl create namespace $namespaceName
kubectl label namespace $namespaceName team=management
kubectl label namespace $namespaceName workloadidentity=true
kubectl annotate namespace $namespaceName scheduler.alpha.kubernetes.io/node-selector="team=management"

#kubectl label namespace $namespaceName workloadidentity=true
#Tolerations only apply to external-secrets on creation - running the manifest

# Add Helm repo for external-secrets
#helm repo add external-secrets https://charts.external-secrets.io



# Deploy Helm chart for external-secrets on to target nodepool and namespace
helm install external-secrets \
  external-secrets/external-secrets \
  --create-namespace \
  --namespace $namespaceName \
  --set "global.tolerations[0].key=team" \
  --set "global.tolerations[0].operator=Equal" \
  --set "global.tolerations[0].value=management" \
  --set "global.tolerations[0].effect=NoSchedule" \
  --set "global.nodeSelector.team=management"

## UNINSTALL Helm chart for external-secrets on to target nodepool and namespace
#helm uninstall external-secrets --namespace $namespaceName

# ---------------------------------
# external-secrets - Access Secret Store
# --------------------------------
ClientID=$AppID
ClientSecret=$AppSecret
Namespace='hello-world-web'
SPSecretName='azure-secret-sp'

# Create New
kubectl create secret generic $SPSecretName \
  --from-literal=ClientID="$ClientID" \
  --from-literal=ClientSecret="$ClientSecret" \
  --namespace $Namespace

# Verify Secret of Service Principal
kubectl describe secret $SPSecretName -n $Namespace
# Get Secret of Service Principal
kubectl get secret $SPSecretName -n $Namespace -o yaml

#Decode the clientID and ClientSecret of Service Principal
kubectl get secret $SPSecretName -n $Namespace -o jsonpath="{.data.ClientID}" | base64 --decode
kubectl get secret $SPSecretName -n $Namespace -o jsonpath="{.data.ClientSecret}" | base64 --decode

# Authenticate to AKV using a service principal *PLEASE CHANGE THE AKV NAME
#CHECK SECRETSTORE MANIFEST: kubectl get SecretStore azure-backend -n hello-world-web -o yaml

kubectl rollout restart deployment -n $Namespace


kubectl apply -f - <<EOF
apiVersion: external-secrets.io/v1
kind: SecretStore
metadata:
  name: azure-backend
  namespace: $Namespace
spec:
  provider:
    azurekv:
      tenantId: "$TenantID"
      vaultUrl: "https://$AKVName.vault.azure.net"
      authSecretRef:
        clientId:
          name: $SPSecretName
          key: ClientID
        clientSecret:
          name: $SPSecretName
          key: ClientSecret
EOF

# ExternalSecret Definition : azure-example (Please wait up to 1min for sync)
#CHECK ExternalSecret MANIFEST: kubectl get ExternalSecret azure-example -n hello-world-web -o yaml
kubectl apply -f - <<EOF
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata:
  name: azure-example
  namespace: $Namespace
spec:
  refreshInterval: 1m  # Change to 1 minute # 1h one hour
  secretStoreRef:
    kind: SecretStore
    name: azure-backend
  target:
    name: azure-secret
  data:
    - secretKey: foobar
      remoteRef:
        key: mySecret
EOF

# Check for AKV secret sync errors from target namespace
#kubectl logs -l app.kubernetes.io/name=external-secrets -n $Namespace --tail=50 | grep 'provider\|auth\|keyVaultName'

# Check for AKV secret sync status (Check for READY status) from target namespace
kubectl get es -n $Namespace

# Check for AKV secret existance from target namespace
kubectl get secret azure-secret -n $Namespace

# Check for AKV secret JSON Variables from target namespace
kubectl get secret azure-secret -n $Namespace -o yaml

# Translate for AKV secret JSON Variables called foobar from target namespace
kubectl get secret azure-secret -n $Namespace -o jsonpath='{.data.foobar}' | base64 --decode


# ---------------------------------
# Deploy cert-manager
# --------------------------------

# Variables for cert-manager
namespaceName='cert-manager'

## UNINSTALL Helm chart for external-secrets on to target nodepool and namespace
#helm uninstall cert-manager --namespace $namespaceName

# Deploy Namespace and taints for cert-manager
kubectl create namespace $namespaceName
#kubectl describe namespace $namespaceName

kubectl label namespace $namespaceName team=management
#kubectl label namespace $namespaceName CriticalAddonsOnly=true
kubectl annotate namespace $namespaceName scheduler.alpha.kubernetes.io/node-selector="team=management"


# Add Helm repo for cert-manager
#helm repo add jetstack https://charts.jetstack.io

# Deploy manifest for cert-manager on to target nodepool and namespace
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.18.2/cert-manager.yaml

# Deploy tolerations for all cert-manager components
#for deployment in cert-manager cert-manager-cainjector cert-manager-webhook; do
#  kubectl patch deployment $deployment -n cert-manager \
#    --type=json \
#    -p='[{"op":"add","path":"/spec/template/spec/tolerations","value":[
#      {"key":"team","operator":"Equal","value":"management","effect":"NoSchedule"},
#      {"key":"CriticalAddonsOnly","operator":"Exists","effect":"NoSchedule"}
#    ]}]'
#done
for deployment in cert-manager cert-manager-cainjector cert-manager-webhook; do
  kubectl patch deployment $deployment -n cert-manager \
    --type=json \
    -p='[{"op":"add","path":"/spec/template/spec/tolerations","value":[
      {"key":"team","operator":"Equal","value":"management","effect":"NoSchedule"}
    ]}]'
done

## UNINSTALL Helm chart for cert-manager on to target nodepool and namespace
# helm uninstall cert-manager --namespace cert-manager

#Get $AKVName

az keyvault certificate create \
  --vault-name $AKVName \
  --name myCert \
  --policy "$(az keyvault certificate get-default-policy)"

az keyvault secret show \
  --vault-name $AKVName \
  --name myCert \
  --query value \
  -o tsv > cert.pfx.b64

base64 -d cert.pfx.b64 > cert.pfx

# Extract private key
openssl pkcs12 -in cert.pfx -nocerts -nodes -out key.pem

# Extract certificate
openssl pkcs12 -in cert.pfx -nokeys -out cert.pem

#If the PFX has no password, just press Enter when prompted.

#Convert the key and certificate to base64
encodedPrivateKey=$(base64 -w 0 key.pem)
encodedCertificate=$(base64 -w 0 cert.pem)

# cert-manager Issues the TLS Certificate
kubectl apply -f - <<EOF
apiVersion: v1
kind: Secret
metadata:
  name: ca-key-pair
  namespace: cert-manager
type: kubernetes.io/tls
data:
  tls.crt: $encodedCertificate
  tls.key: $encodedPrivateKey
EOF

# ---------------------------------
# Deploy kyverno
# --------------------------------
namespaceName='kyverno'

## UNINSTALL Helm chart for kyverno on to target nodepool and namespace
#helm uninstall kyverno --namespace $namespaceName

# Deploy Namespace for kyverno
kubectl create namespace $namespaceName
kubectl label namespace $namespaceName team=management
kubectl annotate namespace $namespaceName scheduler.alpha.kubernetes.io/node-selector="team=management"


#Tolerations only apply to kyverno on creation - running the manifest

# Add Helm repo for kyverno
#helm repo add kyverno https://kyverno.github.io/kyverno/
#helm repo update


# Deploy Helm chart for kyverno on to target nodepool and namespace
helm install kyverno \
  kyverno/kyverno \
  --create-namespace \
  --namespace $namespaceName \
  --set "global.tolerations[0].key=team" \
  --set "global.tolerations[0].operator=Equal" \
  --set "global.tolerations[0].value=management" \
  --set "global.tolerations[0].effect=NoSchedule" \
  --set "global.nodeSelector.team=management"

## UNINSTALL Helm chart for kyverno on to target nodepool and namespace
#helm uninstall kyverno --namespace $namespaceName

# Apply Kyverno Cluster Policy with node-selector annotation
kubectl apply -f - <<EOF
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: add-team-label-annotation
spec:
  rules:
    - name: mutate-new-namespaces
      match:
        resources:
          kinds:
            - Namespace
      mutate:
        patchStrategicMerge:
          metadata:
            labels:
              team: management
            annotations:
              team: management
              scheduler.alpha.kubernetes.io/node-selector: "team=management"
EOF



#---------------------------------
# Kyverno default mutation policy
#---------------------------------

#-----------------------------------------------------------------
# Kyverno cluster access configuration
#-----------------------------------------------------------------

# Day 0 - Kyverno ClusterRole and ClusterRoleBinding to Kyverno Background Controller
kubectl apply -f - <<EOF
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: kyverno:namespace-reader
rules:
  - apiGroups: [""]
    resources: ["namespaces"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: kyverno:namespace-reader
roleRef:
  kind: ClusterRole
  name: kyverno:namespace-reader
  apiGroup: rbac.authorization.k8s.io
subjects:
  - kind: ServiceAccount
    name: kyverno-background-controller
    namespace: kyverno
EOF

# Day 0 - Kyverno RBAC bootstrap for Istio AuthorizationPolicy generation
kubectl apply -f - <<EOF
# --- ClusterRole: Admission Controller access to AuthorizationPolicy ---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: kyverno:admission-controller:istio-access
  labels:
    rbac.kyverno.io/aggregate-to-admission-controller: "true"
rules:
  - apiGroups: ["security.istio.io"]
    resources: ["authorizationpolicies"]
    verbs: ["get", "list", "watch", "create"]

# --- ClusterRoleBinding: Admission Controller binding ---
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: kyverno:admission-controller:istio-access
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: kyverno:admission-controller:istio-access
subjects:
  - kind: ServiceAccount
    name: kyverno-admission-controller
    namespace: kyverno

# --- ClusterRole: Background Controller access for generate rules ---
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: kyverno:background-controller:istio-access
  labels:
    rbac.kyverno.io/aggregate-to-background-controller: "true"
rules:
  - apiGroups: ["security.istio.io"]
    resources: ["authorizationpolicies"]
    verbs: ["get", "create", "watch"]

# --- ClusterRoleBinding: Background Controller binding ---
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: kyverno:background-controller:istio-access
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: kyverno:background-controller:istio-access
subjects:
  - kind: ServiceAccount
    name: kyverno-background-controller
    namespace: kyverno
EOF

# Day 0 - Kyverno mutation policy for team=management
kubectl apply -f - <<EOF
# --- Cilium access ---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: kyverno:background-controller:cilium-access
  labels:
    rbac.kyverno.io/aggregate-to-background-controller: "true"
rules:
  - apiGroups: ["cilium.io"]
    resources: ["ciliumnetworkpolicies"]
    verbs: ["get", "create"]

---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: kyverno:background-controller:cilium-access
roleRef:
  kind: ClusterRole
  name: kyverno:background-controller:cilium-access
  apiGroup: rbac.authorization.k8s.io
subjects:
  - kind: ServiceAccount
    name: kyverno-background-controller
    namespace: kyverno
EOF

#-----------------------------------------------------------------
# Kyverno Policy
#-----------------------------------------------------------------
# Day 0 - Kyverno mutation and validation policy for team=management
kubectl apply -f - <<EOF
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: bootstrap-management-namespaces
spec:
  rules:
    - name: auto-label-team-management
      match:
        resources:
          kinds: ["Namespace"]
      mutate:
        patchStrategicMerge:
          metadata:
            labels:
              +(team): management

    - name: label-istio-injection
      match:
        resources:
          kinds: ["Namespace"]
          selector:
            matchLabels:
              team: management
      mutate:
        patchStrategicMerge:
          metadata:
            labels:
              istio-injection: enabled

    - name: default-deny-authz
      match:
        resources:
          kinds: ["Namespace"]
          selector:
            matchLabels:
              team: management
      generate:
        kind: AuthorizationPolicy
        apiVersion: security.istio.io/v1
        name: allow-nothing
        namespace: "{{ request.object.metadata.name }}"
        data:
          spec: {}

    - name: inject-node-selector-and-tolerations
      match:
        resources:
          kinds: ["Deployment", "StatefulSet", "DaemonSet"]
      preconditions:
        all:
          - key: team
            operator: Equals
            value: management
      mutate:
        patchStrategicMerge:
          spec:
            template:
              spec:
                nodeSelector:
                  team: management
                tolerations:
                  - key: team
                    operator: Equal
                    value: management
                    effect: NoSchedule

    - name: generate-cilium-egress-to-system
      match:
        resources:
          kinds: ["Namespace"]
          selector:
            matchLabels:
              team: management
      generate:
        kind: CiliumNetworkPolicy
        apiVersion: cilium.io/v2
        name: allow-management-to-system-labels
        namespace: "{{ request.object.metadata.name }}"
        data:
          description: Allow egress from management pods to system pods
          endpointSelector:
            matchLabels:
              team: management
          egress:
            - toEndpoints:
                - matchLabels:
                    group: system

    - name: generate-cilium-egress-to-app
      match:
        resources:
          kinds: ["Namespace"]
          selector:
            matchLabels:
              team: management
      generate:
        kind: CiliumNetworkPolicy
        apiVersion: cilium.io/v2
        name: allow-management-to-application-labels
        namespace: "{{ request.object.metadata.name }}"
        data:
          description: Allow egress from management pods to application pods
          endpointSelector:
            matchLabels:
              team: management
          egress:
            - toEndpoints:
                - matchLabels:
                    team: application

    - name: restrict-workload-identity
      match:
        resources:
          kinds: ["Pod"]
      preconditions:
        all:
          - key: "{{ request.namespace.labels.workloadidentity }}"
            operator: NotEquals
            value: "true"
      validate:
        message: "Workload identity usage is restricted in namespaces without workloadidentity=true"
        pattern:
          spec:
            =(serviceAccountName): "!*"
EOF


#-----------------------------------------------------------------
# Kyverno Policy
#-----------------------------------------------------------------
# Day 0 - Kyverno mutation and validation policy for team=application
kubectl apply -f - <<EOF
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: bootstrap-application-namespaces
spec:
  rules:
    - name: auto-label-team-application
      match:
        resources:
          kinds: ["Namespace"]
      mutate:
        patchStrategicMerge:
          metadata:
            labels:
              +(team): application

    - name: label-istio-injection
      match:
        resources:
          kinds: ["Namespace"]
          selector:
            matchLabels:
              team: application
      mutate:
        patchStrategicMerge:
          metadata:
            labels:
              istio-injection: enabled

    - name: default-deny-authz
      match:
        resources:
          kinds: ["Namespace"]
          selector:
            matchLabels:
              team: application
      generate:
        kind: AuthorizationPolicy
        apiVersion: security.istio.io/v1
        name: allow-nothing
        namespace: "{{ request.object.metadata.name }}"
        data:
          spec: {}

    - name: inject-node-selector-and-tolerations
      match:
        resources:
          kinds: ["Deployment", "StatefulSet", "DaemonSet"]
      preconditions:
        all:
          - key: team
            operator: Equals
            value: application
      mutate:
        patchStrategicMerge:
          spec:
            template:
              spec:
                nodeSelector:
                  team: application
                tolerations:
                  - key: team
                    operator: Equal
                    value: application
                    effect: NoSchedule

    - name: generate-cilium-egress-to-system
      match:
        resources:
          kinds: ["Namespace"]
          selector:
            matchLabels:
              team: application
      generate:
        kind: CiliumNetworkPolicy
        apiVersion: cilium.io/v2
        name: allow-application-to-system-labels
        namespace: "{{ request.object.metadata.name }}"
        data:
          description: Allow egress from application pods to system pods
          endpointSelector:
            matchLabels:
              team: application
          egress:
            - toEndpoints:
                - matchLabels:
                    group: system

    - name: generate-cilium-egress-to-management
      match:
        resources:
          kinds: ["Namespace"]
          selector:
            matchLabels:
              team: application
      generate:
        kind: CiliumNetworkPolicy
        apiVersion: cilium.io/v2
        name: allow-application-to-management-labels
        namespace: "{{ request.object.metadata.name }}"
        data:
          description: Allow egress from application pods to management pods
          endpointSelector:
            matchLabels:
              team: application
          egress:
            - toEndpoints:
                - matchLabels:
                    team: management

    - name: restrict-workload-identity
      match:
        resources:
          kinds: ["Pod"]
      preconditions:
        all:
          - key: "{{ request.namespace.labels.workloadidentity }}"
            operator: NotEquals
            value: "true"
      validate:
        message: "Workload identity usage is restricted in namespaces without workloadidentity=true"
        pattern:
          spec:
            =(serviceAccountName): "!*"
EOF


# ---------------------------------
# Test Kyverno Mutation Default Policy
# --------------------------------

# TEST NAMESPACE CREATION
namespaceName='kyverno-test-namespace'
# Deploy Test Namespace
kubectl create namespace $namespaceName
# Check labels on Test Namespace
kubectl get ns $namespaceName --show-labels
# Check Test Namespace resources
kubectl get authorizationpolicy -n $namespaceName
kubectl get ciliumnetworkpolicy -n $namespaceName

# Check Kyverno Policy Reports
kubectl get clusterpolicyreport
kubectl get policyreport -n $namespaceName


#Deploy into the target AKS Cluster to management node pool
kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: $namespaceName-web
  namespace: $namespaceName
  labels: 
    team: $team
spec:
  replicas: 2
  selector:
    matchLabels:
      app: $namespaceName-web
  template:
    metadata:
      labels:
        app: $namespaceName-web
    spec:
      tolerations:
        - key: "team"
          operator: "Equal"
          value: "$team"
          effect: "NoSchedule"
      containers:
        - name: hello-world-web
          image: mytestacr000001.azurecr.io/samples/hello-world-web:latest
          ports:
            - containerPort: 80
          imagePullPolicy: Always
      imagePullSecrets:
        - name: acr-auth-web
EOF

# ---------------------------------
# Applying Cilium Network Policies
# --------------------------------

LABEL_SELECTOR_app="team=application"  # adjust as needed
POLICY_NAME_1="deny-application-to-management-labels"
POLICY_NAME_2="deny-application-to-system-labels"
# Loop over matching namespaces
for ns in $(kubectl get ns -l $LABEL_SELECTOR_app -o json | jq -r '.items[].metadata.name'); do
  echo "Applying policy to namespace: $ns"

kubectl apply -f - <<EOF
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: $POLICY_NAME_1
  namespace: $ns
spec:
  description: "Deny egress from application pods to management pods"
  endpointSelector:
    matchLabels:
      team: application
  egressDeny:
  - toEndpoints:
    - matchLabels:
        team: management
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: $POLICY_NAME_2
  namespace: $ns
spec:
  description: "Deny egress from application pods to system pods"
  endpointSelector:
    matchLabels:
      team: application
  egressDeny:
  - toEndpoints:
    - matchLabels:
        group: system
EOF

done


LABEL_SELECTOR_mgt="team=management"   # adjust as needed
POLICY_NAME_3="allow-management-to-system-labels"
POLICY_NAME_4="allow-management-to-application-labels"
# Loop over matching namespaces
for ns in $(kubectl get ns -l $LABEL_SELECTOR_mgt -o json | jq -r '.items[].metadata.name'); do
  echo "Applying policy to namespace: $ns"

kubectl apply -f - <<EOF
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: $POLICY_NAME_3
  namespace: $ns
spec:
  description: "Allow egress from management pods to system pods"
  endpointSelector:
    matchLabels:
      team: management
  egress:
  - toEndpoints:
    - matchLabels:
        group: system
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: $POLICY_NAME_4
  namespace: $ns
spec:
  description: "Allow egress from management pods to application pods"
  endpointSelector:
    matchLabels:
      team: management
  egress:
  - toEndpoints:
    - matchLabels:
        team: application
EOF

done


# Label all known system namespaces with the group=system label
namespaces=(kube-public kube-system kube-node-lease aks-istio-egress aks-istio-ingress aks-istio-system)

for ns in "${namespaces[@]}"; do
  echo "Labeling $ns with group=system"
  kubectl label ns "$ns" group=system --overwrite
done


LABEL_SELECTOR_sys="group=system"   # adjust as needed
POLICY_NAME_5="allow-system-to-management-labels"
POLICY_NAME_6="allow-system-to-application-labels"
# Loop over matching namespaces
for ns in $(kubectl get ns -l $LABEL_SELECTOR_sys -o json | jq -r '.items[].metadata.name'); do
  echo "Applying policy to namespace: $ns"

kubectl apply -f - <<EOF
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: $POLICY_NAME_5
  namespace: $ns
spec:
  description: "Allow egress from system pods to management pods"
  endpointSelector:
    matchLabels:
      group: system
  egress:
  - toEndpoints:
    - matchLabels:
        team: management
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: $POLICY_NAME_6
  namespace: $ns
spec:
  description: "Allow egress from system pods to application pods"
  endpointSelector:
    matchLabels:
      group: system
  egress:
  - toEndpoints:
    - matchLabels:
        team: application
EOF

done


# ---------------------------------
# Installing Kyverno CLI 
# --------------------------------
curl -LO https://github.com/kyverno/kyverno/releases/download/v1.12.0/kyverno-cli_v1.12.0_linux_x86_64.tar.gz
tar -xvf kyverno-cli_v1.12.0_linux_x86_64.tar.gz
sudo cp kyverno /usr/local/bin/

# ---------------------------------
# Installing SPLUNK OTEL COLLECTOR AND FORWARD LOGS TO AZURE STORAGE ACCOUNT (log analytics) - NOT WORKING
# --------------------------------
#deploy a log analytics workspace
az monitor log-analytics workspace create \
  --resource-group $MyResourceGroup \
  --workspace-name MyLogAnalyticsWorkspace \
  --location $MyLocation

#Get log analytics shared key
SHARED_KEY=$(az monitor log-analytics workspace get-shared-keys \
  --resource-group $MyResourceGroup \
  --workspace-name MyLogAnalyticsWorkspace \
  --query "primarySharedKey" -o tsv)


#Use the access keys to create a Docker registry secret in splunk-otel-collector namespace
kubectl create secret docker-registry acr-auth-web \
  --docker-server=mytestacr000001.azurecr.io \
  --docker-username=mytestacr000001 \
  --docker-password=$ACRPassword \
  --docker-email=$email \
  --namespace=splunk-otel-collector

#Check secret in splunk-otel-collector namespace
kubectl get secret acr-auth-web -n splunk-otel-collector
# Check for AKV secret JSON Variables
kubectl get secret acr-auth-web -n splunk-otel-collector -o yaml

#Docker tag hello-world container image
sudo docker tag otelproxysign $ACRLoginServer/samples/otelproxysign:latest

#Docker push hello-world container image to ACR
sudo docker push $ACRLoginServer/samples/otelproxysign:latest

kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: log-signing-proxy
  namespace: splunk-otel-collector
spec:
  replicas: 1
  selector:
    matchLabels:
      app: log-signing-proxy
  template:
    metadata:
      labels:
        app: log-signing-proxy
    spec:
      containers:
      - name: proxy
        image: $ACRLoginServer/samples/otelproxysign:latest
        ports:
          - containerPort: 5000
        imagePullPolicy: Always
      imagePullSecrets:
        - name: acr-auth-web
---
apiVersion: v1
kind: Service
metadata:
  name: log-signing-proxy
  namespace: splunk-otel-collector
spec:
  selector:
    app: log-signing-proxy
  ports:
    - protocol: TCP
      port: 80
      targetPort: 5000
EOF

# Saved as splunk_values.yaml - to Log Analytics Workspace
clusterName: "aksclustertest1235"

splunkPlatform:
  endpoint: "http://localhost"
  token: "dummy-token"

agent:
  extraVolumes:
    - name: azure-file
      persistentVolumeClaim:
        claimName: splunk-otel-collector
  extraVolumeMounts:
    - name: azure-file
      mountPath: /mnt/azurefile

  config:
    exporters:
      otlphttp:
        endpoint: http://log-signing-proxy.splunk-otel-collector.svc.cluster.local:80
        headers:
          Content-Type: "application/json"
          Log-Type: "CustomLog_Otel"
        tls:
          insecure: true
      debug:
        #verbosity: detailed    # Outputs full details of each telemetry record, often spanning multiple lines.
        verbosity: normal       # Outputs roughly one line per telemetry record.
        #verbosity: basic       #Outputs a single-line summary per batch of telemetry data.

    receivers:
      filelog:
        include:
          - /var/log/containers/*.log
        start_at: beginning

    processors:
      batch: {}

    service:
      pipelines:
        logs:
          receivers: [filelog]
          processors: [batch]
          exporters: [otlphttp, debug]

#UPDATE TO SPLUNK OTEL splunk_values.yaml file
helm upgrade splunk-otel-collector splunk-otel-collector/splunk-otel-collector \
  -f splunk_values.yaml --namespace splunk-otel-collector

# Check all pods in splunk-otel-collector with label app=log-signing-proxy
kubectl get pod -l app=log-signing-proxy -n splunk-otel-collector
# Check all pods in splunk-otel-collector
kubectl get pods -n splunk-otel-collector

# ---------------------------------
# Installing SPLUNK OTEL COLLECTOR AND FORWARD LOGS TO AZURE STORAGE ACCOUNT (Fileshare)
# --------------------------------

#team="application"
team="management"

#curl https://raw.githubusercontent.com/helm/helm/master/scripts/get-helm-3 | bash

namespaceName="splunk-otel-collector"
kubectl create namespace $namespaceName
kubectl label namespace $namespaceName istio-injection=enabled

#Persist fileshare as persistant storage on AKS
ACCOUNT_KEY=$(az storage account keys list \
  --resource-group $MyResourceGroup \
  --account-name myteststg001 \
  --query "[0].value" -o tsv)

kubectl create secret generic azure-files-secret \
  --from-literal=azurestorageaccountname=myteststg001 \
  --from-literal=azurestorageaccountkey=$ACCOUNT_KEY \
  -n $namespaceName

#--------LOCAL LOGGING-------

# Saved as splunk_local_values.yaml - to local
clusterName: "aksclustertest1235"

splunkPlatform:
  endpoint: "http://localhost"
  token: "dummy-token"

agent:
  extraVolumes:
    - name: azure-blob
      persistentVolumeClaim:
        claimName: azure-blob-pvc
  extraVolumeMounts:
    - name: azure-blob
      mountPath: /mnt/blob

  config:
    exporters:
      file:
        path: /mnt/blob/otel-logs.json
    receivers:
      filelog:
        include:
          - /host/var/log/containers/*.log
        start_at: beginning
    processors:
      batch: {}

    exporters:
      debug:
        verbosity: detailed

    service:
      pipelines:
        logs:
          receivers: [filelog]
          processors: [batch]
          exporters: [debug]

#UPDATE TO SPLUNK OTEL splunk_local_values.yaml file
helm upgrade splunk-otel-collector splunk-otel-collector/splunk-otel-collector \
  -f splunk_local_values.yaml --namespace splunk-otel-collector

#UNINSTALL SPLUNK OTEL
#helm uninstall splunk-otel-collector -n $namespaceName

#install without access token
helm install splunk-otel-collector splunk-otel-collector/splunk-otel-collector \
  -f splunk_local_values.yaml --namespace $namespaceName

#--------LOCAL LOGGING-------

# Saved as splunk_files_values.yaml - to fileshare
clusterName: "aksclustertest1235"

splunkPlatform:
  endpoint: "http://localhost"
  token: "dummy-token"

agent:
  extraVolumes:
    - name: azure-file
      persistentVolumeClaim:
        claimName: splunk-otel-collector
  extraVolumeMounts:
    - name: azure-file
      mountPath: /mnt/azurefile

  config:
    exporters:
      file:
        path: /mnt/azurefile/otel-logs.json
        format: json               # Can be 'json' or 'text'
        flush_interval: 1s
        rotation:
          max_megabytes: 10     # Rotate after ### MB
          max_backups: 10        # Keep up to ### rotated files
          max_days: 3           #Keep up to 3 days worth
      #debug:
        #verbosity: detailed    # Outputs full details of each telemetry record, often spanning multiple lines.
        #verbosity: normal       # Outputs roughly one line per telemetry record.
        #verbosity: basic       #Outputs a single-line summary per batch of telemetry data.

    receivers:
      filelog:
        include:
          - /var/log/containers/*.log
        start_at: beginning

    processors:
      batch: {}

    service:
      pipelines:
        logs:
          receivers: [filelog]
          processors: [batch]
          exporters: [file]

#UPDATE TO SPLUNK OTEL splunk_files_values.yaml file
helm upgrade splunk-otel-collector splunk-otel-collector/splunk-otel-collector \
  -f splunk_files_values.yaml --namespace splunk-otel-collector

#UNINSTALL SPLUNK OTEL
#helm uninstall splunk-otel-collector -n $namespaceName

#install without access token
helm install splunk-otel-collector splunk-otel-collector/splunk-otel-collector \
  -f splunk_files_values.yaml --namespace $namespaceName

#list all pods from the namespace
kubectl get pods -n $namespaceName

## IF CRASHLOOPBACKOFF ERRORS OCCUR, PLEASE CHECK YOUR SPLUNK_VALUES.YAML CONFIGURATION.
#kubectl describe pod splunk-otel-collector-agent-6mmjj -n $namespaceName


#Check the logs being generated from all agent pods
kubectl logs -n $namespaceName -l component=otel-collector-agent

#Define a PersistentVolume (PV) and PersistentVolumeClaim (PVC) - to Fileshare
kubectl apply -f - <<EOF
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: azurefile-splunk
provisioner: kubernetes.io/azure-file
mountOptions:
  - dir_mode=0777
  - file_mode=0777
parameters:
  storageAccount: myteststg001
  location: SouthCentralUS
---
apiVersion: v1
kind: PersistentVolume
metadata:
  name: $namespaceName
  namespace: $namespaceName
spec:
  capacity:
    storage: 5Gi
  accessModes:
    - ReadWriteMany
  storageClassName: azurefile-splunk
  azureFile:
    secretName: azure-files-secret  # Matches your created secret
    shareName: mysharedrive
    readOnly: false
  mountOptions:
    - dir_mode=0777
    - file_mode=0777
    - uid=1000
    - gid=1000
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: $namespaceName
  namespace: $namespaceName
spec:
  accessModes:
    - ReadWriteMany  
  resources:
    requests:
      storage: 5Gi
  storageClassName: azurefile-splunk
  volumeName: $namespaceName
EOF


#Check PVC status
kubectl get pvc $namespaceName -n splunk-otel-collector


#Check running pods in splunk otel collector
kubectl get pods -n splunk-otel-collector

#Check logs of running pods in splunk otel collector
kubectl logs splunk-otel-collector-agent-cgddx -n splunk-otel-collector

#Use a Debug Pod with Shell Access
kubectl apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: azurefile-debug
  namespace: splunk-otel-collector
spec:
  containers:
  - name: debug
    image: busybox
    command: ["sleep", "3600"]
    volumeMounts:
    - mountPath: "/mnt/azurefile"
      name: azurefile
  volumes:
  - name: azurefile
    persistentVolumeClaim:
      claimName: splunk-otel-collector
EOF

#Log into the debug pod and check the fileshare contents
kubectl exec -it azurefile-debug -n splunk-otel-collector -- /bin/sh

#Run inside pod and check contents of otel-logs.json
ls /mnt/azurefile
cat /mnt/azurefile/otel-logs.json

#Create a test file in fileshare from pod
echo "manual test log" > /mnt/azurefile/test.txt
ls /mnt/azurefile
cat /mnt/azurefile/test.txt


# ---------------------------------
# Installing SPLUNK OTEL COLLECTOR AND FORWARD LOGS TO AZURE STORAGE ACCOUNT (Blob) -- WORKING
# --------------------------------

#team="application"
team="management"

#curl https://raw.githubusercontent.com/helm/helm/master/scripts/get-helm-3 | bash

namespaceName="splunk-otel-collector"
kubectl create namespace $namespaceName
kubectl label namespace $namespaceName istio-injection=enabled

#Obtain account keys of the target storage account
ACCOUNT_KEY=$(az storage account keys list \
  --resource-group $MyResourceGroup \
  --account-name myteststg001 \
  --query "[0].value" -o tsv)

#Enable Blobfuse2 CSI Driver Installed on AKS
az aks enable-addons \
  --addons blob-csi-driver \
  --name $AKSClusterName \
  --resource-group $MyResourceGroup

#For general use
kubectl create secret generic azure-blob-secret \
  --from-literal=azurestorageaccountname=myteststg001 \
  --from-literal=azurestorageaccountkey=$ACCOUNT_KEY \
  -n $namespaceName

#Create Kubernetes Secret for Blobfuse2 via the CSI Driver
kubectl create secret generic blobfuse2-secret \
  --from-literal=azurestorageaccountname=myteststg001 \
  --from-literal=azurestorageaccountkey=$ACCOUNT_KEY \
  -n $namespaceName


#Define Persistent Volume and Claim for Blob Mount (using blobfuse2)
kubectl apply -f - <<EOF
apiVersion: v1
kind: PersistentVolume
metadata:
  name: pv-blobfuse2
spec:
  capacity:
    storage: 5Gi
  accessModes:
    - ReadWriteMany
  persistentVolumeReclaimPolicy: Retain
  storageClassName: blobfuse2
  csi:
    driver: blob.csi.azure.com
    volumeHandle: blobfuse2-volume
    readOnly: false
    volumeAttributes:
      containerName: mycontainer
      storageAccount: myteststg001
    nodeStageSecretRef:
      name: blobfuse2-secret
      namespace: splunk-otel-collector
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: azure-blob-pvc
  namespace: splunk-otel-collector
spec:
  accessModes:
    - ReadWriteMany
  storageClassName: blobfuse2
  resources:
    requests:
      storage: 5Gi
EOF

# Saved as splunk_blob_values.yaml - to blob
clusterName: "aksclustertest1235"

splunkPlatform:
  endpoint: "http://localhost"
  token: "dummy-token"

agent:
  extraVolumes:
    - name: azure-blob
      persistentVolumeClaim:
        claimName: azure-blob-pvc
  extraVolumeMounts:
    - name: azure-blob
      mountPath: /mnt/blob

  config:
    receivers:
      filelog:
        include:
          - /var/log/containers/*.log
        start_at: beginning

    processors:
      k8sattributes:
        extract:
          metadata:
            - k8s.pod.name
            - k8s.namespace.name
            - k8s.container.name
            - k8s.node.name

    exporters:
      file:
        path: /mnt/blob/otel-logs.json
        format: json
        flush_interval: 10s
        rotation:
          max_megabytes: 100     # Rotate after ### MB
          max_backups: 20        # Keep up to ### rotated files
          max_days: 2            # Keep up to ### days of files 

    service:
      pipelines:
        logs:
          receivers: [filelog]
          processors: [batch]
          exporters: [file]


#UPDATE TO SPLUNK OTEL splunk_values.yaml file
helm upgrade splunk-otel-collector splunk-otel-collector/splunk-otel-collector \
  -f splunk_blob_values.yaml --namespace splunk-otel-collector

#UNINSTALL SPLUNK OTEL
#helm uninstall splunk-otel-collector -n $namespaceName

#install without access token
helm install splunk-otel-collector splunk-otel-collector/splunk-otel-collector \
  -f splunk_blob_values.yaml --namespace $namespaceName

#list all pods from the namespace
kubectl get pods -n $namespaceName

#Check the logs being generated from all agent pods
kubectl logs -n $namespaceName -l app=splunk-otel-collector

#Check PVC status
kubectl get pvc azure-blob-pvc -n splunk-otel-collector

#Check logs of running pods in splunk otel collector
kubectl logs splunk-otel-collector-agent-2ncdl -n splunk-otel-collector

#Check logs collected in directory of the splunk-otel-collector-pod
kubectl exec -it splunk-otel-collector-agent-2ncdl -n splunk-otel-collector -- ls /var/log/containers

# Use a Debug Pod with Shell Access for Blob Storage
kubectl apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: azureblob-debug
  namespace: splunk-otel-collector
spec:
  containers:
  - name: debug
    image: busybox
    command: ["sleep", "3600"]
    volumeMounts:
    - mountPath: "/mnt/blob"
      name: azureblob
  volumes:
  - name: azureblob
    persistentVolumeClaim:
      claimName: azure-blob-pvc
EOF

#Log into the debug pod and check the fileshare contents
kubectl exec -it azureblob-debug -n splunk-otel-collector -- /bin/sh

#Run inside pod and check contents of otel-logs.json
ls /mnt/blob
cat /mnt/blob/otel-logs.json

#Create a test file in fileshare from pod
echo "manual test log" > /mnt/blob/test.txt
ls /mnt/blob
cat /mnt/blob/test.txt

# ---------------------------------
# Installing CROWDSTRIKE FALCON OPERATOR
# --------------------------------

#3. Install Falcon Operator
kubectl apply -f https://raw.githubusercontent.com/CrowdStrike/falcon-helm/main/operator.yaml

#4. Configure Falcon Sensor helm chart
helm repo add crowdstrike https://crowdstrike.github.io/falcon-helm

#helm install falcon-sensor crowdstrike/falcon-sensor \
#  --set falcon.cid="<your-crowdstrike-cid>" \
#  --set falcon.apikey="<your-api-key>" \
#  --set falcon.region="<your-region>"

namespaceName="falcon-sensor"

# Deploy Namespace for falcon-sensor
kubectl create namespace $namespaceName
kubectl label namespace $namespaceName team=management
kubectl label namespace $namespaceName workloadidentity=true
kubectl annotate namespace $namespaceName scheduler.alpha.kubernetes.io/node-selector="team=management"


crowstrikeImageLocation="mytestacr000001.azurecr.io/samples/hello-world-web"
crowdstrikeRegion="us-1"
crowdstrikeCid="0123456789abcdef0123456789abcdef-01"

#4. Deploy the Falcon Sensor helm chart
helm install falcon-sensor crowdstrike/falcon-sensor \
  --set falcon.cid="$crowdstrikeCid" \
  --set falconSecret.enabled=false \
  --set falcon.region="$crowdstrikeRegion" \
  --set image.repository="$crowstrikeImageLocation" \
  --create-namespace \
  --namespace $namespaceName \
  --dry-run

#UNINSTALL SPLUNK OTEL
#helm uninstall falcon-sensor -n $namespaceName

#5. Verify Installation
kubectl get pods -n $namespaceName


# ---------------------------------
# Installing CROWDSTRIKE FALCON OPERATOR IMAGE
# --------------------------------

🛠 Step-by-Step: Download the Falcon Sensor Image
✅ 1. Log in to the Falcon Console
Go to falcon.crowdstrike.com and sign in with your CrowdStrike credentials.

✅ 2. Navigate to Sensor Downloads
In the left-hand menu, click “Host Setup and Management”

Then select “Sensor Downloads”

✅ 3. Choose Your Platform
Select the appropriate sensor for your environment (Linux, Windows, macOS, or containerized sensor for Kubernetes)

Click the Download icon next to the version you need

✅ 4. (Optional) Push to Your Registry
If you're using AKS and want to deploy via Helm, you’ll need to:

Tag the image for your registry (e.g., Azure Container Registry)

Push it using Docker:

bash
docker tag falcon-node-sensor <your-registry>/falcon-node-sensor
docker push <your-registry>/falcon-node-sensor

NOTES:
Thank you for installing the CrowdStrike Falcon Helm Chart!

Access to the Falcon Linux and Container Sensor downloads at registry.crowdstrike.com are
required to complete the install of this Helm chart. If an internal registry is used instead of registry.crowdstrike.com.
the containerized sensor must be present in a container registry accessible from Kubernetes installation.
CrowdStrike Falcon sensors will deploy across all nodes in your Kubernetes cluster after
installing this Helm chart. The default image name to deploy a kernel sensor to a node is `falcon-node-sensor`.

When utilizing your own registry, an extremely common error on installation is accidentally forgetting to add your containerized
sensor to your local image registry prior to executing `helm install`. Please read the Helm Chart's readme
for more deployment considerations.