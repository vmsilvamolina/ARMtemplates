# Changelog

## [Unreleased]

### Added

- `bicep/modules/nsg.bicep` — NSG de subnet con regla base anti movimiento lateral (SSH/RDP saliente a la VNet) y reglas extra opcionales (van antes de la regla base).

### Changed

- Repo renombrado de `ARMtemplates` a `azure-bicep-hardened`. GitHub redirige los links anteriores.
- `container-apps-private`, `sql-private`, `storage-private`: los resource IDs de red pasan a ser opcionales; vacíos, el template crea su propia VNet con `modules/vnet.bicep` y `modules/nsg.bicep` (private endpoints en subnet sin default outbound; en Container Apps, subnet /23 delegada a `Microsoft.App/environments`). Los `.bicepparam` de ejemplo ya no usan resource IDs placeholder.
- `aks-baseline`: la NSG de nodos usa `modules/nsg.bicep`.
- `aks-baseline`: API `2026-09-01`.
- `container-apps-private`: sin `logAnalyticsWorkspaceId` crea su propio workspace; los diagnostics del environment y del ACR quedan siempre activos. El ejemplo de `allowedIngressCidrs` apunta a la VNet propia del template.
- `jenkins`, `firewall-hub-spoke`: las NSGs se crean con `modules/nsg.bicep` (resultado idéntico según what-if).
- `bicep-build.yml`, `security-scan.yml`: el trigger `push` se limita a `master` (no corren al pushear tags).
- Workflows: Bicep CLI fijo en `v0.50.24` (descargado de la release oficial) en vez del que trae el runner, para que local y CI usen los mismos tipos.

## [1.0.0] - 2026-12-06

### Changed

- Migración completa de ARM JSON a Bicep para los 4 templates del repo.
- `webapp-redis`: reemplazo de claves en texto plano por Key Vault + managed identity.
- `webapp-redis`: el Key Vault inline se reemplaza por el módulo `key-vault.bicep` (agrega `softDeleteRetentionInDays`, purge protection y diagnostics del vault).
- `webapp-frontdoor`: migración de Front Door classic a Front Door Premium + WAF, origin lock-down.
- `jenkins`: NSG restringida, autenticación solo por SSH key, sin dependencias de marketplace externo.
- `webapp.bicep`, `webapp-redis.bicep`, `jenkins.bicep` ahora aceptan `logAnalyticsWorkspaceId` opcional para diagnostics.
- `webapp`, `jenkins`, `aks-baseline`: los diagnostic settings arman sus listas de categorías con `logsEnabled(...)` / `allMetrics` importados de `modules/diagnostics.bicep` en vez de repetir los bloques inline.
- `sql-private`: Microsoft Defender for SQL + vulnerability assessment (sin storage account) + auditing hacia Azure Monitor.
- `storage-private`: SKU `Standard_ZRS`, `allowSharedKeyAccess: false`, soft-delete de blobs y contenedores (7 días).
- `webapp`, `webapp-frontdoor`: managed identity `SystemAssigned`, `clientAffinityEnabled: false`, `alwaysOn`, `http20Enabled`, `healthCheckPath: /health`.
- `webapp-redis`: `alwaysOn`, `http20Enabled`, `healthCheckPath: /health`.
- `jenkins`: regla NSG que deniega salida SSH/RDP hacia el resto de la VNet (anti movimiento lateral), `defaultOutboundAccess: false` en la subnet, `caching: ReadWrite` en el disco.
- `ps-rule.yaml`: config de PSRule.Rules.Azure — excluye reglas de costo/tier/tags fuera del alcance de estos templates de demo; documenta el criterio en el propio archivo.
- `ps-rule.yaml`: excluye `Azure.ACR.GeoReplica` (requiere un segundo registry Premium).
- `aks-baseline`: Kubernetes `1.36`, `disableLocalAccounts`, `enableRBAC`, auto-upgrade (`stable` + `NodeImage`) con ventanas de mantenimiento, add-ons Azure Policy / Secrets Store CSI / Container Insights, Defender, load balancer Standard, node pool VMSS con autoscaler y zonas, diagnostics con `kube-audit-admin`, `guard` y logs de plataforma.
- `firewall-hub-spoke`: threat intel en modo `Deny`, NSG en la subnet de workload (anti movimiento lateral) y `defaultOutboundAccess: false`.
- `webapp-redis`: `enableNonSslPort: false` explícito.
- `ps-rule.yaml`: excluye `Azure.AKS.UptimeSLA` (tier pago) y declara `secretsUserPrincipalIds` como parámetro no sensible.
- `aks-baseline`: API `2026-05-01`. `subnetId` y `logAnalyticsWorkspaceId` pasan a ser opcionales: vacíos, el template crea su propia VNet (NSG con regla anti movimiento lateral, `defaultOutboundAccess: false`, Network Contributor de la identidad del cluster sobre la subnet) y su Log Analytics workspace. El `.bicepparam` de ejemplo ya no usa resource IDs placeholder.
- `jenkins`, `firewall-hub-spoke`: las VNets se crean con `modules/vnet.bicep` (resultado idéntico según what-if).
- `ps-rule.yaml`: excluye `Azure.Log.Replication` (replicación cross-region del workspace, costo).
- `security-scan.yml`: usa el Bicep CLI del runner vía `PSRULE_AZURE_BICEP_PATH` y también corre ante cambios en `ps-rule.yaml` o en el propio workflow; admite `workflow_dispatch`.
- `bicep-whatif.yml`: también corre ante cambios en el propio workflow.

### Added

- `bicep/` con los 4 templates migrados.
- `.github/workflows/` con build y security scan (PSRule.Rules.Azure).
- `.github/workflows/bicep-whatif.yml` — `az deployment group what-if` de cada template contra un RG real, auth por OIDC (sin secretos), resultado en el Step Summary del PR.
- `bicepconfig.json` con analyzers de seguridad habilitados.
- `bicep/modules/log-analytics.bicep` y `bicep/modules/private-endpoint.bicep` — módulos reusables.
- `bicep/modules/diagnostics.bicep` — tipo `diagnosticCategory` y función `logsEnabled` compartidos vía `import` de compile-time.
- `bicep/modules/key-vault.bicep` — módulo reusable de Key Vault hardened (RBAC-only, soft-delete + purge protection, firewall en Deny), consumido por `webapp-redis`.
- `bicep/storage-private.bicep` y `bicep/sql-private.bicep` — recursos sin acceso público, solo private endpoint.
- `bicep/firewall-hub-spoke.bicep` — companion IaC del post "Azure Firewall vs NSGs".
- `bicep/aks-baseline.bicep` — AKS privado con Entra ID + Azure RBAC.
- `bicep/container-apps-private.bicep` — Container Apps en environment interno + ACR Premium privado, pull por user-assigned managed identity, ingress restringido por CIDR.
- `bicep/modules/private-dns-wildcard.bicep` — private DNS zone con wildcard a IP privada, para dominios conocidos recién en runtime.
- `bicep/modules/vnet.bicep` — VNet con subnets tipadas (`subnetConfig`: NSG, route table, delegation y `defaultOutboundAccess` opcionales), usada por `jenkins`, `firewall-hub-spoke` y `aks-baseline`.
- `bicep/*.bicepparam` — archivo de parámetros de ejemplo por template, usado por `PowerShellDeployExample.ps1`.

### Fixed

- `security-scan.yml`: PSRule no encontraba el Bicep CLI y salteaba archivos sin fallar las reglas; el job quedaba en rojo desde octubre.
- `bicep-build.yml`: el workflow ahora también buildea `bicep/modules/*.bicep` y valida los `*.bicepparam`.

### Kept

- ARM JSON originales, como referencia histórica.
