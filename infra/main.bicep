targetScope = 'subscription'

@minLength(1)
param resourceGroupName string
@minLength(1)
param apiAppName string
@minLength(1)
param frontendAppName string
@minLength(1)
param containerAppsEnvironmentName string
@minLength(1)
param registryName string
@minLength(1)
param pullIdentityName string
@minLength(1)
param appInsightsName string
@minLength(1)
param workspaceName string
@minLength(1)
param alertName string
@minLength(1)
param actionGroupName string
@minLength(36)
@maxLength(36)
param entraClientId string
@minLength(36)
@maxLength(36)
param entraUserId string

resource lab 'Microsoft.Resources/resourceGroups@2024-03-01' existing = {
  name: resourceGroupName
}

// Snapshot the images before writing either app. A missing app must fail rather
// than silently deploying a placeholder or an earlier release.
resource currentApi 'Microsoft.App/containerApps@2025-01-01' existing = {
  scope: lab
  name: apiAppName
}
resource currentFrontend 'Microsoft.App/containerApps@2025-01-01' existing = {
  scope: lab
  name: frontendAppName
}

module apps 'core/host/container-app.bicep' = {
  scope: lab
  name: 'grubify-apps-${uniqueString(deployment().name)}'
  params: {
    location: currentApi.location
    apiAppName: apiAppName
    frontendAppName: frontendAppName
    apiImage: currentApi.properties.template.containers[0].image
    frontendImage: currentFrontend.properties.template.containers[0].image
    containerAppsEnvironmentName: containerAppsEnvironmentName
    registryName: registryName
    pullIdentityName: pullIdentityName
    appInsightsName: appInsightsName
    workspaceName: workspaceName
    alertName: alertName
    actionGroupName: actionGroupName
    entraClientId: entraClientId
    entraUserId: entraUserId
  }
}

output AZURE_RESOURCE_GROUP string = lab.name
output FRONTEND_URL string = apps.outputs.frontendUrl
output API_BASE_URL string = '${apps.outputs.frontendUrl}/api'
