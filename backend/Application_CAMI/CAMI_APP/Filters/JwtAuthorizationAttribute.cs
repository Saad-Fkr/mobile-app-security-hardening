
using System;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Security.Claims;
using System.Threading;
using System.Web.Http;
using System.Web.Http.Controllers;
using System.Web.Http.Filters;
using System.Configuration;
using System.IdentityModel.Tokens.Jwt;
using Microsoft.IdentityModel.Tokens;

namespace CAMI_APP.Filters
{
    public class JwtAuthorizationAttribute : AuthorizationFilterAttribute
    {
        public override void OnAuthorization(HttpActionContext actionContext)
        {
            // Autoriser les requêtes OPTIONS (CORS)
            if (actionContext.Request.Method == HttpMethod.Options)
                return;

            // Autoriser les méthodes explicitement publiques
            bool allowAnonymous =
                actionContext.ActionDescriptor
                    .GetCustomAttributes<AllowAnonymousAttribute>().Any()
                ||
                actionContext.ActionDescriptor.ControllerDescriptor
                    .GetCustomAttributes<AllowAnonymousAttribute>().Any();

            if (allowAnonymous)
                return;

            // Récupérer le header Authorization
            var authorization = actionContext.Request.Headers.Authorization;

            if (authorization == null ||
                authorization.Scheme != "Bearer" ||
                string.IsNullOrWhiteSpace(authorization.Parameter))
            {
                DenyRequest(actionContext);
                return;
            }

            try
            {
                string secret = ConfigurationManager.AppSettings["JwtSecret"];
                string issuer = ConfigurationManager.AppSettings["JwtIssuer"];
                string audience = ConfigurationManager.AppSettings["JwtAudience"];

                if (string.IsNullOrWhiteSpace(secret) ||
                    string.IsNullOrWhiteSpace(issuer) ||
                    string.IsNullOrWhiteSpace(audience))
                {
                    DenyRequest(actionContext);
                    return;
                }

                byte[] keyBytes = Convert.FromBase64String(secret);

                var validationParameters = new TokenValidationParameters
                {
                    ValidateIssuerSigningKey = true,
                    IssuerSigningKey = new SymmetricSecurityKey(keyBytes),

                    ValidateIssuer = true,
                    ValidIssuer = issuer,

                    ValidateAudience = true,
                    ValidAudience = audience,

                    ValidateLifetime = true,
                    RequireExpirationTime = true,
                    ClockSkew = TimeSpan.FromSeconds(30)
                };

                var handler = new JwtSecurityTokenHandler();

                SecurityToken validatedToken;

                ClaimsPrincipal principal = handler.ValidateToken(
                    authorization.Parameter,
                    validationParameters,
                    out validatedToken
                );

                Thread.CurrentPrincipal = principal;
                actionContext.RequestContext.Principal = principal;
            }
            catch (Exception)
            {
                DenyRequest(actionContext);
            }
        }

        private void DenyRequest(HttpActionContext actionContext)
        {
            actionContext.Response = actionContext.Request.CreateResponse(
                HttpStatusCode.Unauthorized,
                "Token absent, invalide ou expiré."
            );
        }
    }
}
