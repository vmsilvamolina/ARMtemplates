@export()
@description('Subnet de la VNet. Los campos opcionales en null dejan el default de Azure.')
type subnetConfig = {
  name: string
  addressPrefix: string
  @description('Resource ID de la NSG asociada')
  nsgId: string?
  @description('Resource ID de la route table asociada')
  routeTableId: string?
  @description('Service delegation, ej: Microsoft.App/environments')
  delegation: string?
  @description('false = sin SNAT implícito de Azure; la salida tiene que ser explícita (NAT, LB, firewall)')
  defaultOutboundAccess: bool?
}

@description('Nombre de la VNet')
param vnetName string

param location string = resourceGroup().location

@description('Address spaces de la VNet')
param addressPrefixes string[]

param subnets subnetConfig[]

resource vnet 'Microsoft.Network/virtualNetworks@2023-09-01' = {
  name: vnetName
  location: location
  properties: {
    addressSpace: {
      addressPrefixes: addressPrefixes
    }
    subnets: [for s in subnets: {
      name: s.name
      properties: {
        addressPrefix: s.addressPrefix
        defaultOutboundAccess: s.?defaultOutboundAccess
        networkSecurityGroup: s.?nsgId == null ? null : {
          id: s.nsgId!
        }
        routeTable: s.?routeTableId == null ? null : {
          id: s.routeTableId!
        }
        delegations: s.?delegation == null ? [] : [
          {
            name: replace(s.delegation!, '/', '.')
            properties: {
              serviceName: s.delegation!
            }
          }
        ]
      }
    }]
  }
}

output vnetId string = vnet.id
output vnetName string = vnet.name
@description('Resource IDs de las subnets, en el mismo orden que el parámetro subnets')
output subnetIds string[] = [for s in subnets: '${vnet.id}/subnets/${s.name}']
