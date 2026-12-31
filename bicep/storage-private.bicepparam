using './storage-private.bicep'

param storageAccountName = 'myappstore01'
// Sin subnetId/vnetId el template crea su propia VNet. Para usar una existente:
// param subnetId = '/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>/subnets/<subnet>'
// param vnetId = '/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>'
