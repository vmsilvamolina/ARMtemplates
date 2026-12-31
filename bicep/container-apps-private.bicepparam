using './container-apps-private.bicep'

param appName = 'myapp'
// Sin vnetId el template crea su propia VNet (environment /23 delegada + PE /24).
// Para usar una existente, pasar los tres IDs:
// param vnetId = '/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>'
// param infrastructureSubnetId = '<vnetId>/subnets/<subnet /27+ delegada a Microsoft.App/environments>'
// param privateEndpointSubnetId = '<vnetId>/subnets/<subnet de private endpoints>'
param containerImage = 'mcr.microsoft.com/k8se/quickstart:latest'
param targetPort = 80
// Solo los spokes/subnets que consumen la app. Vacío = cualquier origen de la VNet.
param allowedIngressCidrs = [
  '10.1.0.0/24'
]
// param logAnalyticsWorkspaceId = '/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.OperationalInsights/workspaces/<law>'
