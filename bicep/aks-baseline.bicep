import { allMetrics, logsEnabled } from 'modules/diagnostics.bicep'

@minLength(3)
param clusterName string

param location string = resourceGroup().location

@description('Resource ID de una subnet existente para los nodos. Vacío = el template crea su propia VNet')
param subnetId string = ''

@description('Address space de la VNet propia (solo si subnetId está vacío)')
param vnetAddressPrefix string = '10.240.0.0/16'

@description('Prefijo de la subnet de nodos de la VNet propia (solo si subnetId está vacío)')
param nodeSubnetPrefix string = '10.240.0.0/22'

@description('Resource ID del Log Analytics workspace. Vacío = el template crea uno')
param logAnalyticsWorkspaceId string = ''

@description('Object ID del grupo de Azure AD que será admin del cluster')
param aadAdminGroupObjectId string

@allowed(['Standard_DS2_v2', 'Standard_D4s_v5'])
param nodeVmSize string = 'Standard_D4s_v5'

@description('Nodos iniciales y mínimo del autoscaler')
param nodeCount int = 3

@description('Máximo de nodos del autoscaler')
param nodeMaxCount int = 5

@description('Zonas de disponibilidad del node pool. Vacío en regiones sin zonas.')
param availabilityZones string[] = ['1', '2', '3']

param kubernetesVersion string = '1.36'

@description('Día de la ventana de mantenimiento para upgrades automáticos (cluster y OS de nodos)')
@allowed(['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'])
param maintenanceDayOfWeek string = 'Sunday'

@description('Hora de inicio (UTC, HH:mm) de la ventana de mantenimiento')
param maintenanceStartTime string = '03:00'

// Ventana semanal compartida por los upgrades del cluster y del OS de los nodos.
var maintenanceWindow = {
  schedule: {
    weekly: {
      intervalWeeks: 1
      dayOfWeek: maintenanceDayOfWeek
    }
  }
  durationHours: 4
  utcOffset: '+00:00'
  startTime: maintenanceStartTime
}

var createVnet = empty(subnetId)
var createWorkspace = empty(logAnalyticsWorkspaceId)

// NSG de subnet: los defaults de Azure permiten tráfico intra-VNet y del load
// balancer; AKS maneja sus reglas de servicios en la NSG del node resource group.
// Acá solo se corta SSH/RDP lateral desde los nodos hacia el resto de la VNet.
resource nodesNsg 'Microsoft.Network/networkSecurityGroups@2023-09-01' = if (createVnet) {
  name: '${clusterName}-nodes-nsg'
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

module vnet 'modules/vnet.bicep' = if (createVnet) {
  name: '${clusterName}-vnet-deploy'
  params: {
    vnetName: '${clusterName}-vnet'
    location: location
    addressPrefixes: [
      vnetAddressPrefix
    ]
    subnets: [
      {
        name: 'nodes-subnet'
        addressPrefix: nodeSubnetPrefix
        nsgId: nodesNsg.id
        // El egress de los nodos sale por el load balancer Standard (outboundType loadBalancer).
        defaultOutboundAccess: false
      }
    ]
  }
}

module workspace 'modules/log-analytics.bicep' = if (createWorkspace) {
  name: '${clusterName}-law-deploy'
  params: {
    workspaceName: '${clusterName}-law'
    location: location
  }
}

var nodeSubnetId = createVnet ? vnet!.outputs.subnetIds[0] : subnetId
var workspaceId = createWorkspace ? workspace!.outputs.workspaceId : logAnalyticsWorkspaceId

resource aks 'Microsoft.ContainerService/managedClusters@2026-05-01' = {
  name: clusterName
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    kubernetesVersion: kubernetesVersion
    dnsPrefix: clusterName
    enableRBAC: true
    // Sin kubeconfig de admin local: todo acceso pasa por Entra ID + Azure RBAC.
    disableLocalAccounts: true
    apiServerAccessProfile: {
      enablePrivateCluster: true
    }
    aadProfile: {
      managed: true
      enableAzureRBAC: true
      adminGroupObjectIDs: [
        aadAdminGroupObjectId
      ]
    }
    networkProfile: {
      networkPlugin: 'azure'
      networkPolicy: 'azure'
      loadBalancerSku: 'standard'
    }
    autoUpgradeProfile: {
      upgradeChannel: 'stable'
      nodeOSUpgradeChannel: 'NodeImage'
    }
    addonProfiles: {
      azurepolicy: {
        enabled: true
      }
      // Secrets Store CSI Driver: los secretos se montan desde Key Vault.
      azureKeyvaultSecretsProvider: {
        enabled: true
        config: {
          enableSecretRotation: 'true'
        }
      }
      // Container Insights
      omsagent: {
        enabled: true
        config: {
          logAnalyticsWorkspaceResourceID: workspaceId
        }
      }
    }
    securityProfile: {
      defender: {
        logAnalyticsWorkspaceResourceId: workspaceId
        securityMonitoring: {
          enabled: true
        }
      }
    }
    agentPoolProfiles: [
      {
        name: 'system'
        mode: 'System'
        type: 'VirtualMachineScaleSets'
        maxPods: 50
        count: nodeCount
        enableAutoScaling: true
        minCount: nodeCount
        maxCount: nodeMaxCount
        availabilityZones: availabilityZones
        vmSize: nodeVmSize
        vnetSubnetID: nodeSubnetId
        osType: 'Linux'
      }
    ]
  }
}

resource autoUpgradeSchedule 'Microsoft.ContainerService/managedClusters/maintenanceConfigurations@2026-05-01' = {
  parent: aks
  name: 'aksManagedAutoUpgradeSchedule'
  properties: {
    maintenanceWindow: maintenanceWindow
  }
}

resource nodeOSUpgradeSchedule 'Microsoft.ContainerService/managedClusters/maintenanceConfigurations@2026-05-01' = {
  parent: aks
  name: 'aksManagedNodeOSUpgradeSchedule'
  properties: {
    maintenanceWindow: maintenanceWindow
  }
}

resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: '${clusterName}-diagnostics'
  scope: aks
  properties: {
    workspaceId: workspaceId
    logs: logsEnabled([
      // kube-audit-admin en vez de kube-audit: registra las operaciones que
      // modifican estado sin el volumen (y costo) de cada get/list.
      'kube-audit-admin'
      'guard'
      'kube-apiserver'
      'kube-controller-manager'
      'kube-scheduler'
      'cluster-autoscaler'
    ])
    metrics: allMetrics
  }
}

// Con la VNet propia, la identidad del cluster necesita Network Contributor
// sobre la subnet para manejar el load balancer interno y las IPs de los nodos.
// Con una subnet existente este permiso lo da quien administra esa VNet.
resource nodeSubnetRef 'Microsoft.Network/virtualNetworks/subnets@2023-09-01' existing = if (createVnet) {
  name: '${clusterName}-vnet/nodes-subnet'
}

resource networkContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (createVnet) {
  name: guid(nodeSubnetRef.id, clusterName, 'Network Contributor')
  scope: nodeSubnetRef
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '4d97b98b-1d4f-4787-a291-c67834d212e7')
    principalId: aks.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

output aksPrivateFqdn string = aks.properties.privateFQDN
output aksIdentityPrincipalId string = aks.identity.principalId
