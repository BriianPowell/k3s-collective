<#ftl output_format="HTML" auto_esc=true>
<#-- Landing page for the server root. Only a sign-in link: no links to the administration
     console, the admin realm or the server product. The realm name below is the one users sign in to. -->
<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="color-scheme" content="light">
    <meta name="robots" content="noindex">
    <title>Powell's Place</title>
    <link rel="icon" type="image/png" href="${baseUrl}${resourcesPath}/img/favicon.png">
    <link rel="stylesheet" href="${baseUrl}${resourcesPath}/css/welcome.css">
  </head>
  <body data-page-id="welcome">
    <main class="window">
      <header class="title-bar">
        <img class="title-icon" src="${baseUrl}${resourcesPath}/img/favicon.png" alt="" width="18" height="18">
        <h1 class="title-text">Powell's Place</h1>
      </header>
      <div class="window-body">
        <#if bootstrap>
          <#-- Only on a brand-new server with no admin user yet. -->
          <p>Initial server setup is required. Create an administrator with the server's <code>bootstrap-admin</code> command, then reload this page.</p>
        <#else>
          <p>Sign in to manage your account.</p>
          <a class="button" href="${baseUrl}realms/inferno/account/">Sign in</a>
        </#if>
      </div>
    </main>
  </body>
</html>
