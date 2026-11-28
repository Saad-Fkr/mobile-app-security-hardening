
using System;
using System.Data.SqlClient;
using System.Configuration;
using System.Web.Http;
using System.Security.Claims;
using System.IdentityModel.Tokens.Jwt;
using Microsoft.IdentityModel.Tokens;
using CAMI_APP.Models;
using System.Web.Http.Cors;

namespace CAMI_APP.Controllers
{
    [RoutePrefix("api/auth")]
    [EnableCors(origins: "*", headers: "*", methods: "*")]
    public class AuthController : ApiController
    {
        [HttpPost]
        [Route("login")]
        public IHttpActionResult Login([FromBody] User loginInfo)
        {
            if (loginInfo == null ||
                string.IsNullOrWhiteSpace(loginInfo.Societe) ||
                string.IsNullOrWhiteSpace(loginInfo.Password))
            {
                return BadRequest("Veuillez fournir le nom de la société et le mot de passe.");
            }

            try
            {
                var connectionSetting =
                    ConfigurationManager.ConnectionStrings["CamiConnection"];

                if (connectionSetting == null ||
                    string.IsNullOrWhiteSpace(connectionSetting.ConnectionString))
                {
                    return InternalServerError();
                }

                string connectionString = connectionSetting.ConnectionString;

                using (SqlConnection connection = new SqlConnection(connectionString))
                {
                    string query = @"SELECT USERCODE, USERSOC
                                     FROM ZACCES
                                     WHERE USERSOC = @Societe
                                     AND USERCODE = @Password";

                    using (SqlCommand command = new SqlCommand(query, connection))
                    {
                        command.Parameters.Add("@Societe", System.Data.SqlDbType.NChar, 3)
                            .Value = loginInfo.Societe.Trim();

                        command.Parameters.Add("@Password", System.Data.SqlDbType.NChar, 4)
                            .Value = loginInfo.Password.Trim();

                        connection.Open();

                        using (SqlDataReader reader = command.ExecuteReader())
                        {
                            if (reader.Read())
                            {
                                string id = Convert.ToString(reader["USERCODE"]).Trim();
                                string societe = Convert.ToString(reader["USERSOC"]).Trim();

                                // Récupération de la configuration JWT
                                string secret = ConfigurationManager.AppSettings["JwtSecret"];
                                string issuer = ConfigurationManager.AppSettings["JwtIssuer"];
                                string audience = ConfigurationManager.AppSettings["JwtAudience"];

                                if (string.IsNullOrWhiteSpace(secret) ||
                                    string.IsNullOrWhiteSpace(issuer) ||
                                    string.IsNullOrWhiteSpace(audience))
                                {
                                    return InternalServerError();
                                }

                                // Conversion de la clé Base64
                                byte[] keyBytes = Convert.FromBase64String(secret);

                                if (keyBytes.Length < 32)
                                {
                                    return InternalServerError();
                                }

                                var securityKey = new SymmetricSecurityKey(keyBytes);

                                var credentials = new SigningCredentials(
                                    securityKey,
                                    SecurityAlgorithms.HmacSha256
                                );

                                // Informations intégrées dans le JWT
                                var claims = new[]
                                {
                                    new Claim(ClaimTypes.NameIdentifier, id),
                                    new Claim("Societe", societe)
                                };

                                DateTime now = DateTime.UtcNow;
                                DateTime expiration = now.AddHours(8);

                                var token = new JwtSecurityToken(
                                    issuer: issuer,
                                    audience: audience,
                                    claims: claims,
                                    notBefore: now,
                                    expires: expiration,
                                    signingCredentials: credentials
                                );

                                string jwt = new JwtSecurityTokenHandler()
                                    .WriteToken(token);

                                // Réponse envoyée à Flutter
                                return Ok(new
                                {
                                    Id = id,
                                    Societe = societe,
                                    Token = jwt,
                                    TokenType = "Bearer",
                                    ExpiresIn = 28800,
                                    Message = "Connexion réussie !"
                                });
                            }
                        }
                    }
                }

                return BadRequest("Nom de société ou mot de passe incorrect.");
            }
            catch (Exception)
            {
                // Ne pas exposer les détails internes au client
                return InternalServerError();
            }
        }
    }
}
