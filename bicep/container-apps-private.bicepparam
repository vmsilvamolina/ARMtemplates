using './container-apps-private.bicep'

param appName = 'myapp'
// Sin vnetId el template crea su propia VNet (environment /23 delegada + PE /24).
// Para usar una existente, pasar los tres IDs:
// param vnetId = '/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>'
// param infrastructureSubnetId = '<vnetId>/subnets/<subnet /27+ delegada a Microsoft.App/environments>'
// param privateEndpointSubnetId = '<vnetId>/subnets/<subnet de private endpoints>'
param containerImage = 'mcr.microsoft.com/k8se/quickstart:latest'
param targetPort = 80
// CIDRs con acceso al ingress. El ejemplo permite solo la VNet propia del
// template (vnetAddressPrefix). Para consumidores en un spoke peered, listar
// sus CIDRs, ej: ['10.1.0.0/24']. Vacío = sin restricción (PSRule lo marca).
param allowedIngressCidrs = [
  '10.253.0.0/22'
]
// Sin logAnalyticsWorkspaceId el template crea su propio workspace. Para usar uno existente:
// param logAnalyticsWorkspaceId = '/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.OperationalInsights/workspaces/<law>'
