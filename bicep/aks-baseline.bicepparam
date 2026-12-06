using './aks-baseline.bicep'

param clusterName = 'myapp-aks'
// Sin subnetId ni logAnalyticsWorkspaceId el template crea su propia VNet y
// workspace. Para usar recursos existentes, pasar sus resource IDs:
// param subnetId = '/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>/subnets/<subnet>'
// param logAnalyticsWorkspaceId = '/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.OperationalInsights/workspaces/<law>'
// Grupo de Entra ID con rol admin sobre el cluster vía Azure RBAC.
param aadAdminGroupObjectId = '00000000-0000-0000-0000-000000000000'
param nodeVmSize = 'Standard_D4s_v5'
param nodeCount = 3
param kubernetesVersion = '1.36'
