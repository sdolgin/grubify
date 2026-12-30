param location string
param apiAppName string
param frontendAppName string
@minLength(1)
param apiImage string
@minLength(1)
param frontendImage string
param containerAppsEnvironmentName string
param registryName string
param pullIdentityName string
param appInsightsName string
param workspaceName string
param alertName string
param actionGroupName string
param entraClientId string
param entraUserId string

resource hosting 'Microsoft.App/managedEnvironments@2025-01-01' existing = {
  name: containerAppsEnvironmentName
}
resource registry 'Microsoft.ContainerRegistry/registries@2023-07-01' existing = {
  name: registryName
}
resource pull 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' existing = {
  name: pullIdentityName
}
resource insights 'Microsoft.Insights/components@2020-02-02' existing = {
  name: appInsightsName
}
resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' existing = {
  name: workspaceName
}
resource notifications 'Microsoft.Insights/actionGroups@2023-01-01' existing = {
  name: actionGroupName
}

var identity = {
  type: 'UserAssigned'
  userAssignedIdentities: {
    '${pull.id}': {}
  }
}
var telemetry = {
  name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
  secretRef: 'appinsights'
}
var sharedConfig = {
  activeRevisionsMode: 'Single'
  maxInactiveRevisions: 100
  registries: [
    {
      server: registry.properties.loginServer
      identity: pull.id
    }
  ]
  secrets: [
    {
      name: telemetry.secretRef
      value: insights.properties.ConnectionString
    }
  ]
}
var httpsIngress = {
  transport: 'auto'
  allowInsecure: false
  traffic: [
    {
      latestRevision: true
      weight: 100
    }
  ]
}

resource api 'Microsoft.App/containerApps@2025-01-01' = {
  name: apiAppName
  location: location
  identity: identity
  properties: {
    managedEnvironmentId: hosting.id
    workloadProfileName: 'Consumption'
    configuration: {
      ...sharedConfig
      ingress: {
        ...httpsIngress
        external: false
        targetPort: 8080
      }
    }
    template: {
      containers: [
        {
          name: 'grubify-api'
          image: apiImage
          resources: {
            cpu: json('0.5')
            memory: '1Gi'
          }
          env: [
            { name: 'ASPNETCORE_URLS', value: 'http://+:8080' }
            { name: 'ASPNETCORE_ENVIRONMENT', value: 'Production' }
            { name: 'AllowedOrigins__0', value: 'https://${frontendAppName}.${hosting.properties.defaultDomain}' }
            { name: 'API_VERSION', value: 'v1' }
            telemetry
          ]
          probes: [
            {
              type: 'Readiness'
              httpGet: { path: '/health/ready', port: 8080 }
              periodSeconds: 10
              timeoutSeconds: 2
              failureThreshold: 3
            }
            {
              type: 'Startup'
              httpGet: { path: '/health/startup', port: 8080 }
              periodSeconds: 5
              timeoutSeconds: 2
              failureThreshold: 24
            }
          ]
        }
      ]
      // Carts and orders are in process memory.
      scale: {
        minReplicas: 1
        maxReplicas: 1
        cooldownPeriod: 300
        pollingInterval: 30
      }
    }
  }
}

resource frontend 'Microsoft.App/containerApps@2025-01-01' = {
  name: frontendAppName
  location: location
  identity: identity
  properties: {
    managedEnvironmentId: hosting.id
    workloadProfileName: 'Consumption'
    configuration: {
      ...sharedConfig
      ingress: {
        ...httpsIngress
        external: true
        targetPort: 80
      }
    }
    template: {
      containers: [
        {
          name: 'grubify-frontend'
          image: frontendImage
          resources: {
            cpu: json('0.25')
            memory: '0.5Gi'
          }
          env: [
            { name: 'REACT_APP_API_BASE_URL', value: '/api' }
            { name: 'GRUBIFY_API_HOST', value: api.properties.configuration.ingress.fqdn }
            telemetry
          ]
        }
      ]
      scale: {
        minReplicas: 0
        maxReplicas: 2
        cooldownPeriod: 300
        pollingInterval: 30
      }
    }
  }
}

resource auth 'Microsoft.App/containerApps/authConfigs@2025-01-01' = {
  parent: frontend
  name: 'current'
  properties: {
    platform: { enabled: true }
    httpSettings: { requireHttps: true }
    globalValidation: {
      unauthenticatedClientAction: 'RedirectToLoginPage'
      redirectToProvider: 'azureactivedirectory'
    }
    identityProviders: {
      azureActiveDirectory: {
        enabled: true
        isAutoProvisioned: false
        registration: {
          clientId: entraClientId
          openIdIssuer: uri(environment().authentication.loginEndpoint, '${tenant().tenantId}/v2.0')
        }
        validation: {
          allowedAudiences: [entraClientId]
          defaultAuthorizationPolicy: {
            allowedPrincipals: { identities: [entraUserId] }
          }
        }
      }
    }
  }
}

var enabledLogs = [
  'ContainerAppHTTPLogs'
  'ContainerAppConsoleLogs'
  'ContainerAppSystemLogs'
]
var disabledLogs = [
  'AppEnvSpringAppConsoleLogs'
  'AppEnvSessionConsoleLogs'
  'AppEnvSessionPoolEventLogs'
  'AppEnvSessionLifeCycleLogs'
]
var workspaceRetention = { enabled: false, days: 0 }
resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  scope: hosting
  name: 'grubify-http'
  properties: {
    workspaceId: workspace.id
    logs: [for category in concat(enabledLogs, disabledLogs): {
      category: category
      enabled: contains(enabledLogs, category)
      retentionPolicy: workspaceRetention
    }]
    metrics: [
      {
        category: 'AllMetrics'
        enabled: false
        retentionPolicy: workspaceRetention
      }
    ]
  }
}

resource httpErrors 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: alertName
  location: 'global'
  properties: {
    description: 'Alert when Grubify returns HTTP 5xx errors — triggers SRE Agent investigation'
    enabled: true
    severity: 3
    scopes: [api.id]
    evaluationFrequency: 'PT1M'
    windowSize: 'PT5M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'http5xx'
          metricName: 'Requests'
          metricNamespace: 'microsoft.app/containerapps'
          operator: 'GreaterThan'
          threshold: 5
          timeAggregation: 'Total'
          criterionType: 'StaticThresholdCriterion'
          dimensions: [
            { name: 'statusCodeCategory', operator: 'Include', values: ['5xx'] }
          ]
        }
      ]
    }
    actions: [{ actionGroupId: notifications.id }]
  }
}

output frontendUrl string = 'https://${frontend.properties.configuration.ingress.fqdn}'
