@description('Nombre del logical SQL server')
param sqlServerName string

@description('Nombre de la base de datos')
param databaseName string

param location string = resourceGroup().location

@description('Object ID del admin de Azure AD (usuario o grupo)')
param aadAdminObjectId string

@description('Nombre del admin de Azure AD')
param aadAdminLogin string

@description('Resource ID de una subnet existente para el private endpoint. Vacío = el template crea su propia VNet. Se pasa junto con vnetId')
param subnetId string = ''

@description('Resource ID de la VNet existente (para linkear la private DNS zone). Se pasa junto con subnetId')
param vnetId string = ''

@description('Address space de la VNet propia (solo si subnetId está vacío)')
param vnetAddressPrefix string = '10.251.0.0/24'

var createVnet = empty(subnetId)

module peNsg 'modules/nsg.bicep' = if (createVnet) {
  name: '${sqlServerName}-pe-nsg-deploy'
  params: {
    nsgName: '${sqlServerName}-pe-nsg'
    location: location
  }
}

module vnet 'modules/vnet.bicep' = if (createVnet) {
  name: '${sqlServerName}-vnet-deploy'
  params: {
    vnetName: '${sqlServerName}-vnet'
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

@allowed(['Basic', 'S0', 'S1', 'GP_Gen5_2'])
param skuName string = 'S0'

resource sqlServer 'Microsoft.Sql/servers@2023-08-01' = {
  name: sqlServerName
  location: location
  properties: {
    administrators: {
      administratorType: 'ActiveDirectory'
      principalType: 'User'
      login: aadAdminLogin
      sid: aadAdminObjectId
      azureADOnlyAuthentication: true
    }
    publicNetworkAccess: 'Disabled'
    minimalTlsVersion: '1.2'
  }
}

resource sqlDatabase 'Microsoft.Sql/servers/databases@2023-08-01' = {
  parent: sqlServer
  name: databaseName
  location: location
  sku: {
    name: skuName
  }
}

// Microsoft Defender for SQL: prerequisito de la evaluación de vulnerabilidades.
resource defenderForSql 'Microsoft.Sql/servers/securityAlertPolicies@2023-08-01' = {
  parent: sqlServer
  name: 'Default'
  properties: {
    state: 'Enabled'
  }
}

// Evaluación de vulnerabilidades sin cuenta de storage (configuración exprés).
resource vulnerabilityAssessment 'Microsoft.Sql/servers/sqlVulnerabilityAssessments@2023-08-01' = {
  parent: sqlServer
  name: 'Default'
  properties: {
    state: 'Enabled'
  }
  dependsOn: [
    defenderForSql
  ]
}

// Auditoría del logical server hacia Log Analytics (Azure Monitor).
resource auditingSettings 'Microsoft.Sql/servers/auditingSettings@2023-08-01' = {
  parent: sqlServer
  name: 'default'
  properties: {
    state: 'Enabled'
    isAzureMonitorTargetEnabled: true
  }
}

module privateEndpoint 'modules/private-endpoint.bicep' = {
  name: '${sqlServerName}-pe-deploy'
  params: {
    privateEndpointName: '${sqlServerName}-sql-pe'
    location: location
    targetResourceId: sqlServer.id
    groupId: 'sqlServer'
    subnetId: peSubnetId
    privateDnsZoneName: 'privatelink${environment().suffixes.sqlServerHostname}'
    vnetId: peVnetId
  }
}

output sqlServerFqdn string = sqlServer.properties.fullyQualifiedDomainName
