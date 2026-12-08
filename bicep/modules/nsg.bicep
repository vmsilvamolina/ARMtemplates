// NSG de subnet con una regla base anti movimiento lateral: corta SSH/RDP
// saliente hacia el resto de la VNet. El resto del tráfico queda con los
// defaults de Azure (intra-VNet y load balancer permitidos).

@description('Nombre de la NSG')
param nsgName string

param location string = resourceGroup().location

@description('Reglas adicionales (formato de securityRules). Prioridades distintas de 200')
param extraRules array = []

var denyLateralManagement = {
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

resource nsg 'Microsoft.Network/networkSecurityGroups@2023-09-01' = {
  name: nsgName
  location: location
  properties: {
    securityRules: concat([denyLateralManagement], extraRules)
  }
}

output nsgId string = nsg.id
