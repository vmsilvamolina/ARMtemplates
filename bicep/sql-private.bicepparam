using './sql-private.bicep'

param sqlServerName = 'myapp-sql01'
param databaseName = 'appdb'
// Object ID y nombre del usuario o grupo de Entra ID que administra el server.
param aadAdminObjectId = '00000000-0000-0000-0000-000000000000'
param aadAdminLogin = 'sql-admins@contoso.com'
// Sin subnetId/vnetId el template crea su propia VNet. Para usar una existente:
// param subnetId = '/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>/subnets/<subnet>'
// param vnetId = '/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>'
param skuName = 'S0'
