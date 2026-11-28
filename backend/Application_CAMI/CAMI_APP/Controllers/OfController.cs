using System;
using System.Configuration;
using System.Data.SqlClient;
using System.Web.Http;
using System.Web.Http.Cors;
using CAMI_APP.Models;
using CAMI_APP.Filters;

namespace CAMI_APP.Controllers
{
    [JwtAuthorization]
    [EnableCors(origins: "*", headers: "*", methods: "*")]
    public class OfController : ApiController
    {
        private readonly string _connectionString = ConfigurationManager.ConnectionStrings["CamiConnection"]?.ConnectionString;

        // URL d'accès : api/of/230003
        public IHttpActionResult Get(string id)
        {
            try
            {
                using (SqlConnection conn = new SqlConnection(_connectionString))
                {
                    // 🟢 Correction SQL : Ajout de "COLLATE DATABASE_DEFAULT" sur la jointure
                    string query = @"
                        SELECT TOP 1 
                            z.TEMPSNUM, 
                            z.TEMPSCODPF, 
                            z.TEMPSQTECDE,
                            ISNULL(p.PRCNQTEPRO, 0) AS QteFabriquee,
                            ISNULL(NULLIF(RTRIM(LTRIM(p.PRCJJRCONT)), ''), '') AS DateLancementRaw
                        FROM ZTEMPSPROD z
                        LEFT JOIN PRODUCT p 
                               ON p.PRKTNUMERO COLLATE DATABASE_DEFAULT = z.TEMPSNUM COLLATE DATABASE_DEFAULT 
                              AND p.PRKTSOC = '100' 
                              AND p.PRKTLIGNE = '000'
                        WHERE z.TEMPSNUM = @numOf";

                    using (SqlCommand cmd = new SqlCommand(query, conn))
                    {
                        cmd.Parameters.AddWithValue("@numOf", id);
                        conn.Open();

                        using (SqlDataReader reader = cmd.ExecuteReader())
                        {
                            if (reader.Read())
                            {
                                string rawDate = reader["DateLancementRaw"].ToString();

                                var ordre = new OrdreFabrication
                                {
                                    NumOF = reader["TEMPSNUM"].ToString().Trim(),
                                    Produit = reader["TEMPSCODPF"].ToString().Trim(),
                                    QteLancee = Convert.ToDouble(reader["TEMPSQTECDE"]),
                                    QteFabriquee = Convert.ToDouble(reader["QteFabriquee"]),
                                    Client = "Client CAMI Aluminium",
                                    DateLancement = FormatDateErp(rawDate)
                                };

                                return Ok(ordre);
                            }
                        }
                    }
                }

                return NotFound();
            }
            catch (Exception ex)
            {
                return InternalServerError(new Exception("Erreur SQL OfController : " + ex.Message));
            }
        }

        private string FormatDateErp(string rawDate)
        {
            if (!string.IsNullOrWhiteSpace(rawDate) && rawDate.Trim().Length == 8)
            {
                string d = rawDate.Trim();
                return $"{d.Substring(6, 2)}/{d.Substring(4, 2)}/{d.Substring(0, 4)}";
            }
            return "Non spécifiée";
        }
    }
}