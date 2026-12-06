param location string = resourceGroup().location

@description('Prefijo de nombres de recursos')
param namePrefix string = 'hubspoke'

param hubVnetAddressPrefix string = '10.0.0.0/16'
param hubFirewallSubnetPrefix string = '10.0.0.0/26'
param spokeVnetAddressPrefix string = '10.1.0.0/16'
param spokeWorkloadSubnetPrefix string = '10.1.0.0/24'

var hubVnetName = '${namePrefix}-hub-vnet'
var spokeVnetName = '${namePrefix}-spoke-vnet'
var firewallName = '${namePrefix}-fw'
var firewallPolicyName = '${namePrefix}-fw-policy'
var firewallPipName = '${namePrefix}-fw-pip'
var routeTableName = '${namePrefix}-spoke-rt'
var spokeNsgName = '${namePrefix}-spoke-nsg'

module hubVnet 'modules/vnet.bicep' = {
  name: '${hubVnetName}-deploy'
  params: {
    vnetName: hubVnetName
    location: location
    addressPrefixes: [
      hubVnetAddressPrefix
    ]
    subnets: [
      {
        name: 'AzureFirewallSubnet'
        addressPrefix: hubFirewallSubnetPrefix
      }
    ]
  }
}

resource firewallPip 'Microsoft.Network/publicIPAddresses@2023-09-01' = {
  name: firewallPipName
  location: location
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource firewallPolicy 'Microsoft.Network/firewallPolicies@2023-09-01' = {
  name: firewallPolicyName
  location: location
  properties: {
    threatIntelMode: 'Deny'
  }
}

resource firewallPolicyRuleCollectionGroup 'Microsoft.Network/firewallPolicies/ruleCollectionGroups@2023-09-01' = {
  parent: firewallPolicy
  name: 'DefaultNetworkRuleCollectionGroup'
  properties: {
    priority: 200
    ruleCollections: [
      {
        ruleCollectionType: 'FirewallPolicyFilterRuleCollection'
        name: 'AllowSpokeToInternetHttps'
        priority: 200
        action: {
          type: 'Allow'
        }
        rules: [
          {
            ruleType: 'NetworkRule'
            name: 'allow-https-outbound'
            ipProtocols: [
              'TCP'
            ]
            sourceAddresses: [
              spokeVnetAddressPrefix
            ]
            destinationAddresses: [
              '*'
            ]
            destinationPorts: [
              '443'
            ]
          }
        ]
      }
    ]
  }
}

resource firewall 'Microsoft.Network/azureFirewalls@2023-09-01' = {
  name: firewallName
  location: location
  properties: {
    sku: {
      name: 'AZFW_VNet'
      tier: 'Standard'
    }
    firewallPolicy: {
      id: firewallPolicy.id
    }
    ipConfigurations: [
      {
        name: 'fw-ipconfig'
        properties: {
          subnet: {
            id: hubVnet.outputs.subnetIds[0]
          }
          publicIPAddress: {
            id: firewallPip.id
          }
        }
      }
    ]
  }
}

resource routeTable 'Microsoft.Network/routeTables@2023-09-01' = {
  name: routeTableName
  location: location
  properties: {
    routes: [
      {
        name: 'force-egress-through-firewall'
        properties: {
          addressPrefix: '0.0.0.0/0'
          nextHopType: 'VirtualAppliance'
          nextHopIpAddress: firewall.properties.ipConfigurations[0].properties.privateIPAddress
        }
      }
    ]
  }
}

// Defensa en profundidad: el firewall filtra el egress (norte-sur), el NSG
// corta el movimiento lateral dentro de la VNet (este-oeste).
resource spokeNsg 'Microsoft.Network/networkSecurityGroups@2023-09-01' = {
  name: spokeNsgName
  location: location
  properties: {
    securityRules: [
      {
        name: 'deny-outbound-management-to-vnet'
        properties: {
          access: 'Deny'
          direction: 'Outbound'
          priority: 200
          protocol: '*'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: 'VirtualNetwork'
          destinationPortRanges: [
            '22'
            '3389'
          ]
        }
      }
    ]
  }
}

module spokeVnet 'modules/vnet.bicep' = {
  name: '${spokeVnetName}-deploy'
  params: {
    vnetName: spokeVnetName
    location: location
    addressPrefixes: [
      spokeVnetAddressPrefix
    ]
    subnets: [
      {
        name: 'workload-subnet'
        addressPrefix: spokeWorkloadSubnetPrefix
        // Sin SNAT implícito de Azure: la única salida es la UDR al firewall.
        defaultOutboundAccess: false
        nsgId: spokeNsg.id
        routeTableId: routeTable.id
      }
    ]
  }
}

// Referencias a las VNets del módulo, para colgarles los peerings como hijos.
resource hubVnetRef 'Microsoft.Network/virtualNetworks@2023-09-01' existing = {
  name: hubVnetName
}

resource spokeVnetRef 'Microsoft.Network/virtualNetworks@2023-09-01' existing = {
  name: spokeVnetName
}

resource hubToSpokePeering 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2023-09-01' = {
  parent: hubVnetRef
  name: 'hub-to-spoke'
  properties: {
    remoteVirtualNetwork: {
      id: spokeVnet.outputs.vnetId
    }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
  }
  // Sin dependsOn a hubVnet: ya está implícito vía spokeVnet -> routeTable -> firewall -> hubVnet.
}

resource spokeToHubPeering 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2023-09-01' = {
  parent: spokeVnetRef
  name: 'spoke-to-hub'
  properties: {
    remoteVirtualNetwork: {
      id: hubVnet.outputs.vnetId
    }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
  }
  // El parent es una referencia existing: hay que esperar al módulo explícitamente.
  dependsOn: [
    spokeVnet
  ]
}

output firewallPrivateIp string = firewall.properties.ipConfigurations[0].properties.privateIPAddress
output spokeWorkloadSubnetId string = spokeVnet.outputs.subnetIds[0]
