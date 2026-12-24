<#ftl output_format="HTML" auto_esc=true>
<#-- Landing page for the server root: a sign-in button for the inferno realm, plus a plain link to
     the administration console while the Keycloak setup is being worked on. Delete the
     "admin-link" block below to take that link off the public page. -->
<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="color-scheme" content="light">
    <#-- Same lock the login pages get from theme.properties (meta=darkreader-lock==true): the page
         has its own palette, so Dark Reader must not recolour it. -->
    <meta name="darkreader-lock" content="true">
    <meta name="robots" content="noindex">
    <title>Powell's Place</title>
    <link rel="icon" type="image/png" href="${baseUrl}${resourcesPath}/img/favicon.png">
    <#-- The package's tokens and window classes first (one vendored file) (theme/vendor/, see tools/sync-win98.sh), then this page's own. -->
    <link rel="stylesheet" href="${baseUrl}${resourcesPath}/css/win98-theme.css">
    <link rel="stylesheet" href="${baseUrl}${resourcesPath}/css/welcome.css">
  </head>
  <body data-page-id="welcome">
    <main class="window win98-window">
      <header class="win98-titlebar">
        <img class="title-icon" src="${baseUrl}${resourcesPath}/img/favicon.png" alt="" width="16" height="16">
        <h1 class="title-text win98-titlebar-title">Powell's Place</h1>
      </header>
      <div class="window-body">
        <#if bootstrap>
          <#-- Only on a brand-new server with no admin user yet. -->
          <p>Initial server setup is required. Create an administrator with the server's <code>bootstrap-admin</code> command, then reload this page.</p>
        <#else>
          <p>Sign in to manage your account.</p>
          <a class="button win98-button" href="${baseUrl}realms/inferno/account/">Sign in</a>
          <#if adminConsoleEnabled>
            <p class="admin-link"><a href="${baseUrl}admin/master/console/">Administration</a></p>
          </#if>
        </#if>
      </div>
    </main>
  </body>
</html>
