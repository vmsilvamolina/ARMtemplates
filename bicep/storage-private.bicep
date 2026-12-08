@minLength(3)
@maxLength(24)
param storageAccountName string

param location string = resourceGroup().location

@description('Resource ID de una subnet existente para el private endpoint. Vacío = el template crea su propia VNet. Se pasa junto con vnetId')
param subnetId string = ''

@description('Resource ID de la VNet existente (para linkear la private DNS zone). Se pasa junto con subnetId')
param vnetId string = ''

@description('Address space de la VNet propia (solo si subnetId está vacío)')
param vnetAddressPrefix string = '10.252.0.0/24'

var createVnet = empty(subnetId)

module peNsg 'modules/nsg.bicep' = if (createVnet) {
  name: '${storageAccountName}-pe-nsg-deploy'
  params: {
    nsgName: '${storageAccountName}-pe-nsg'
    location: location
  }
}

module vnet 'modules/vnet.bicep' = if (createVnet) {
  name: '${storageAccountName}-vnet-deploy'
  params: {
    vnetName: '${storageAccountName}-vnet'
    location: location
    addressPrefixes: [
      vnetAddressPrefix
    ]
    subnets: [
      {
        name: 'pe-subnet'
        addressPrefix: vnetAddressPrefix
        nsgId: peNsg!.outputs.nsgId
        defaultOutboundAccess: false
      }
    ]
  }
}

var peSubnetId = createVnet ? vnet!.outputs.subnetIds[0] : subnetId
var peVnetId = createVnet ? vnet!.outputs.vnetId : vnetId

resource storageAccount 'Microsoft.Storage/storageAccounts@2023-01-01' = {
  name: storageAccountName
  location: location
  kind: 'StorageV2'
  sku: {
    name: 'Standard_ZRS'
  }
  properties: {
    minimumTlsVersion: 'TLS1_2'
    allowBlobPublicAccess: false
    allowSharedKeyAccess: false
    publicNetworkAccess: 'Disabled'
    networkAcls: {
      defaultAction: 'Deny'
    }
  }
}

resource blobServices 'Microsoft.Storage/storageAccounts/blobServices@2023-01-01' = {
  parent: storageAccount
  name: 'default'
  properties: {
    deleteRetentionPolicy: {
      enabled: true
      days: 7
    }
    containerDeleteRetentionPolicy: {
      enabled: true
      days: 7
    }
  }
}

module privateEndpoint 'modules/private-endpoint.bicep' = {
  name: '${storageAccountName}-pe-deploy'
  params: {
    privateEndpointName: '${storageAccountName}-blob-pe'
    location: location
    targetResourceId: storageAccount.id
    groupId: 'blob'
    subnetId: peSubnetId
    privateDnsZoneName: 'privatelink.blob.${environment().suffixes.storage}'
    vnetId: peVnetId
  }
}

output storageAccountId string = storageAccount.id
