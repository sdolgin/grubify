import React from 'react';
import ReactDOM from 'react-dom/client';
import './index.css';
import App from './App';
import reportWebVitals from './reportWebVitals';
import { ApplicationInsights } from '@microsoft/applicationinsights-web';

const connectionString = document.querySelector<HTMLMetaElement>('meta[name="grubify-telemetry"]')?.content;
if (connectionString?.startsWith('InstrumentationKey=')) {
  const insights = new ApplicationInsights({
    config: {
      connectionString,
      enableAutoRouteTracking: true,
      enableUnhandledPromiseRejectionTracking: true,
      disableCookiesUsage: true,
      enableRequestHeaderTracking: false,
      enableResponseHeaderTracking: false,
    }
  });
  insights.loadAppInsights();
  insights.addTelemetryInitializer(item => {
    item.tags = item.tags || [];
    item.tags['ai.cloud.role'] = 'grubify-frontend';
  });
  insights.trackPageView();
}

const root = ReactDOM.createRoot(
  document.getElementById('root') as HTMLElement
);
root.render(
  <React.StrictMode>
    <App />
  </React.StrictMode>
);

// If you want to start measuring performance in your app, pass a function
// to log results (for example: reportWebVitals(console.log))
// or send to an analytics endpoint. Learn more: https://bit.ly/CRA-vitals
reportWebVitals();
