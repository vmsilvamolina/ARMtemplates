import { allMetrics, logsEnabled } from 'modules/diagnostics.bicep'

@minLength(3)
param clusterName string

param location string = resourceGroup().location

@description('Resource ID de la subnet para los nodos de AKS')
param subnetId string

@description('Resource ID del Log Analytics workspace para diagnostics y Container Insights')
param logAnalyticsWorkspaceId string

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

resource aks 'Microsoft.ContainerService/managedClusters@2023-11-01' = {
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
          logAnalyticsWorkspaceResourceID: logAnalyticsWorkspaceId
        }
      }
    }
    securityProfile: {
      defender: {
        logAnalyticsWorkspaceResourceId: logAnalyticsWorkspaceId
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
        vnetSubnetID: subnetId
        osType: 'Linux'
      }
    ]
  }
}

resource autoUpgradeSchedule 'Microsoft.ContainerService/managedClusters/maintenanceConfigurations@2023-11-01' = {
  parent: aks
  name: 'aksManagedAutoUpgradeSchedule'
  properties: {
    maintenanceWindow: maintenanceWindow
  }
}

resource nodeOSUpgradeSchedule 'Microsoft.ContainerService/managedClusters/maintenanceConfigurations@2023-11-01' = {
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
    workspaceId: logAnalyticsWorkspaceId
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

output aksPrivateFqdn string = aks.properties.privateFQDN
output aksIdentityPrincipalId string = aks.identity.principalId
