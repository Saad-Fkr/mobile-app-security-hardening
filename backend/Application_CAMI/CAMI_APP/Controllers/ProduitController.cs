using System;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Data.SqlClient;
using System.Web.Http;
using System.Web.Http.Cors;
using CAMI_APP.Models;

namespace CAMI_APP.Controllers
{
    [RoutePrefix("api/produit")]
    [EnableCors(origins: "*", headers: "*", methods: "*")]
    public class ProduitController : ApiController
    {
        private readonly string connectionString = ConfigurationManager.ConnectionStrings["CamiConnection"].ConnectionString;

        // 📥 1. GET: api/produit/230003
        [HttpGet]
        [Route("{numOF}")]
        public IHttpActionResult GetDetailsOF(string numOF)
        {
            if (string.IsNullOrWhiteSpace(numOF))
            {
                return BadRequest("Le numéro d'OF est obligatoire.");
            }

            try
            {
                string refProduit = "";
                decimal qtePrevue = 0m;
                decimal qteRealisee = 0m;
                string statut = "A"; // 🔄 Modifié 'E' -> 'A' (En attente)
                string dateLancementRaw = "";

                using (SqlConnection connection = new SqlConnection(connectionString))
                {
                    string query = @"
                        DECLARE @QtePrevue DECIMAL(18,4) = 0;
                        DECLARE @QteRealisee DECIMAL(18,4) = 0;
                        DECLARE @Statut VARCHAR(5) = 'A'; -- 🔄 Modifié 'E' -> 'A'
                        DECLARE @RefProduit VARCHAR(50) = '';
                        DECLARE @DateLancement VARCHAR(20) = '';

                        -- 1. Quantité prévue et référence depuis ZTEMPSPROD
                        SELECT TOP 1 
                            @QtePrevue = ISNULL(TEMPSQTECDE, 0),
                            @RefProduit = ISNULL(TEMPSCODPF, '')
                        FROM ZTEMPSPROD
                        WHERE TEMPSNUM = @NumOF AND TEMPSQTECDE IS NOT NULL;

                        -- 2. Cumul des quantités réalisées depuis PRODUCT
                        SELECT 
                            @QteRealisee = ISNULL(SUM(PRCNQTEPRO), 0),
                            @Statut = CASE WHEN MAX(PRCTSOLACP) = 'S' THEN 'S' ELSE 'A' END, -- 🔄 Modifié 'E' -> 'A'
                            @RefProduit = CASE WHEN @RefProduit = '' THEN ISNULL(MAX(PRCTCODEPF), '') ELSE @RefProduit END,
                            @DateLancement = ISNULL(MIN(NULLIF(RTRIM(LTRIM(PRCJJRCONT)), '')), '')
                        FROM PRODUCT 
                        WHERE PRKTSOC = '100' AND PRKTNUMERO = @NumOF;

                        SELECT 
                            @RefProduit AS ReferenceProduit,
                            @QtePrevue AS QuantitePrevue,
                            @QteRealisee AS QuantiteRealisee,
                            @Statut AS Statut,
                            @DateLancement AS DateLancement;";

                    using (SqlCommand command = new SqlCommand(query, connection))
                    {
                        command.Parameters.AddWithValue("@NumOF", SafeString(numOF));
                        connection.Open();

                        using (SqlDataReader reader = command.ExecuteReader())
                        {
                            if (reader.Read())
                            {
                                refProduit = reader["ReferenceProduit"].ToString();
                                qtePrevue = Convert.ToDecimal(reader["QuantitePrevue"]);
                                qteRealisee = Convert.ToDecimal(reader["QuantiteRealisee"]);
                                statut = reader["Statut"].ToString();
                                dateLancementRaw = reader["DateLancement"].ToString();
                            }
                        }
                    }
                }

                return Ok(new
                {
                    numOF = numOF,
                    referenceProduit = refProduit,
                    quantitePrevue = qtePrevue,
                    quantiteRealisee = qteRealisee,
                    statut = statut,
                    dateLancement = FormatDateErp(dateLancementRaw)
                });
            }
            catch (Exception ex)
            {
                return InternalServerError(new Exception("Erreur lors de la récupération : " + ex.Message));
            }
        }

        // 🚀 2. POST: api/produit/demarrer
        [HttpPost]
        [Route("demarrer")]
        public IHttpActionResult DemarrerProduction([FromBody] DemarrageProductionDto dto)
        {
            if (dto == null)
            {
                return BadRequest("Les données transmises sont invalides.");
            }

            try
            {
                decimal quantiteTotaleRealisee = 0m;
                decimal quantitePrevue = 0m;
                decimal quantiteRestante = 0m;
                string statutCalculer = "A"; // 🔄 Modifié 'E' -> 'A'
                string dateLancementRaw = "";

                using (SqlConnection connection = new SqlConnection(connectionString))
                {
                    string query = @"
                        DECLARE @QteRealiseeActuelle DECIMAL(18,4) = 0;
                        DECLARE @QtePrevueActuelle DECIMAL(18,4) = @QuantiteVoulue;
                        DECLARE @StatutActuel VARCHAR(5) = 'A'; -- 🔄 Modifié 'E' -> 'A'
                        DECLARE @DateLancement VARCHAR(20) = @DateDebut;

                        DECLARE @MaxLigneInt INT = -1;
                        DECLARE @MaxRang INT = 0;
                        DECLARE @QteLigne0 DECIMAL(18,4) = -1;

                        -- 1. Quantité prévue depuis ZTEMPSPROD
                        IF (@QtePrevueActuelle <= 0)
                        BEGIN
                            SELECT TOP 1 
                                @QtePrevueActuelle = ISNULL(TEMPSQTECDE, 0)
                            FROM ZTEMPSPROD
                            WHERE TEMPSNUM = @NumOF AND TEMPSQTECDE IS NOT NULL;
                        END

                        -- 2. Analyse des lignes et rangs dans PRODUCT
                        IF EXISTS (SELECT 1 FROM PRODUCT WHERE PRKTSOC = @Societe AND PRKTNUMERO = @NumOF)
                        BEGIN
                            SELECT 
                                @QteRealiseeActuelle = ISNULL(SUM(PRCNQTEPRO), 0),
                                @MaxRang = ISNULL(MAX(PRKNRANG), 0),
                                @MaxLigneInt = ISNULL(MAX(CAST(PRKTLIGNE AS INT)), 0),
                                @StatutActuel = CASE WHEN MAX(PRCTSOLACP) = 'S' THEN 'S' ELSE 'A' END -- 🔄 Modifié 'E' -> 'A'
                            FROM PRODUCT
                            WHERE PRKTSOC = @Societe AND PRKTNUMERO = @NumOF;

                            SELECT TOP 1 @QteLigne0 = ISNULL(PRCNQTEPRO, 0)
                            FROM PRODUCT
                            WHERE PRKTSOC = @Societe AND PRKTNUMERO = @NumOF AND PRKTLIGNE = '000';
                        END

                        DECLARE @QteRestanteActuelle DECIMAL(18,4) = @QtePrevueActuelle - @QteRealiseeActuelle;

                        -- 3. VÉRIFICATION 1 : Objectif déjà atteint ?
                        IF (@StatutActuel = 'S' OR (@QtePrevueActuelle > 0 AND @QteRestanteActuelle <= 0))
                        BEGIN
                            SELECT 
                                1 AS EstInvalide,
                                'OBJECTIF_ATTEINT' AS CodeErreur,
                                @QteRealiseeActuelle AS QuantiteRealisee,
                                @QtePrevueActuelle AS QuantitePrevue,
                                0.0000 AS QuantiteRestante,
                                'S' AS StatutFinal,
                                @DateLancement AS DateLancement;
                            RETURN;
                        END

                        -- 4. VÉRIFICATION 2 : Dépassement ?
                        IF (@QtePrevueActuelle > 0 AND @QuantiteFabriquee > @QteRestanteActuelle)
                        BEGIN
                            SELECT 
                                1 AS EstInvalide,
                                'DEPASSEMENT' AS CodeErreur,
                                @QteRealiseeActuelle AS QuantiteRealisee,
                                @QtePrevueActuelle AS QuantitePrevue,
                                @QteRestanteActuelle AS QuantiteRestante,
                                @StatutActuel AS StatutFinal,
                                @DateLancement AS DateLancement;
                            RETURN;
                        END

                        -- 5. CALCUL DES CUMULS
                        DECLARE @NouvelleQteRealisee DECIMAL(18,4) = @QteRealiseeActuelle + @QuantiteFabriquee;
                        DECLARE @NouvelleQteRestante DECIMAL(18,4) = @QtePrevueActuelle - @NouvelleQteRealisee;
                        DECLARE @StatutFinal VARCHAR(1) = CASE 
                                                            WHEN @QtePrevueActuelle > 0 AND @NouvelleQteRealisee >= @QtePrevueActuelle THEN 'S'
                                                            ELSE 'A' -- 🔄 Modifié 'E' -> 'A'
                                                         END;
                        DECLARE @QtePrevueStr VARCHAR(20) = CAST(@QtePrevueActuelle AS VARCHAR(20));

                        -- 6. INSERTION DANS PRODUCT
                        IF (@MaxLigneInt = 0 AND @QteLigne0 = 0)
                        BEGIN
                            UPDATE PRODUCT
                            SET PRCNQTEPRO = @QuantiteFabriquee,
                                PRCNQTECDE = @QtePrevueActuelle,
                                PRCTCOMPPF = CASE WHEN @QtePrevueActuelle > 0 THEN @QtePrevueStr ELSE ISNULL(PRCTCOMPPF, '0') END,
                                PRCTSOLACP = @StatutFinal,
                                PRCJJRCONT = LEFT(@DateLancement, 8),
                                PRCTCODEPF = @ReferenceProduit,
                                PRKNRANG   = 1
                            WHERE PRKTSOC = @Societe AND PRKTNUMERO = @NumOF AND PRKTLIGNE = '000';
                        END
                        ELSE
                        BEGIN
                            DECLARE @NouvelleLigneInt INT = @MaxLigneInt + 1;
                            DECLARE @NouvelleLigne VARCHAR(3) = RIGHT('000' + CAST(@NouvelleLigneInt AS VARCHAR(3)), 3);
                            DECLARE @NouveauRang INT = CASE WHEN @MaxRang = 0 THEN (@NouvelleLigneInt + 1) ELSE (@MaxRang + 1) END;

                            INSERT INTO PRODUCT 
                            (
                                PRKTSOC, PRKTNUMERO, PRKTLIGNE, PRKTINDPSF, PRKNRANG,
                                PRCTAFFAIR, PRCTLGNAFF, PRCTREPFAB, PRCTSERIES, PRCTLGSERI,
                                PRCTCODEPF, PRCTCOMPPF, PRCNQTECDE, PRCNQTEPRO, PRCNQTELIT, PRCNQTEREB,
                                PRCTINCIDE, PRCTSOLACP, PRCJJRCONT, PRCSSACONT, PRCTDEPOT,
                                PRCTEMPLA, PRCTNUMLOT, PRCTNATPF, PRCTTYPPF, PRCTSECPF,
                                PRCNPOIDS, PRCNVOLUME
                            ) 
                            VALUES 
                            (
                                @Societe, @NumOF, @NouvelleLigne, '000', @NouveauRang,
                                '', '', '', '', '',
                                @ReferenceProduit, @QtePrevueStr, @QtePrevueActuelle, @QuantiteFabriquee, 0, 0,
                                '', @StatutFinal, LEFT(@DateLancement, 8), '', '001',
                                '', '', '', '', '',
                                0, 0
                            );
                        END

                        IF (@StatutFinal = 'S')
                        BEGIN
                            UPDATE PRODUCT SET PRCTSOLACP = 'S' WHERE PRKTSOC = @Societe AND PRKTNUMERO = @NumOF;
                        END

                        -- 7. SYNCHRONISATION DU STOCK DANS STDEPLOT
                        DECLARE @TotalStockArticle DECIMAL(18,4) = 0;
                        SELECT @TotalStockArticle = ISNULL(SUM(PRCNQTEPRO), 0)
                        FROM PRODUCT
                        WHERE PRKTSOC = @Societe AND PRCTCODEPF = @ReferenceProduit;

                        IF EXISTS (SELECT 1 FROM STDEPLOT WHERE DPKTSOC = @Societe AND DPKTCODART = @ReferenceProduit AND DPKTDEPOT = '001')
                        BEGIN
                            UPDATE STDEPLOT
                            SET DPCNSTOPHY = @TotalStockArticle
                            WHERE DPKTSOC = @Societe AND DPKTCODART = @ReferenceProduit AND DPKTDEPOT = '001';
                        END
                        ELSE
                        BEGIN
                            INSERT INTO STDEPLOT 
                            (
                                DPKTSOC, DPKTCODART, DPKTCOMART, DPKTNUMLOT, DPKTCODENR, 
                                DPKTCODMPL, DPKTDEPOT, DPCNSTOPHY, DPCNRESFER, DPCNENCOUR
                            )
                            VALUES 
                            (
                                @Societe, @ReferenceProduit, '', '', '', 
                                '', '001', @TotalStockArticle, 0, 0
                            );
                        END

                        SELECT 
                            0 AS EstInvalide,
                            'OK' AS CodeErreur,
                            @NouvelleQteRealisee AS QuantiteRealisee,
                            @QtePrevueActuelle AS QuantitePrevue,
                            CASE WHEN @NouvelleQteRestante < 0 THEN 0 ELSE @NouvelleQteRestante END AS QuantiteRestante,
                            @StatutFinal AS StatutFinal,
                            @DateLancement AS DateLancement;";

                    using (SqlCommand command = new SqlCommand(query, connection))
                    {
                        command.Parameters.AddWithValue("@Societe", "100");
                        command.Parameters.AddWithValue("@NumOF", SafeString(dto.NumOF));
                        command.Parameters.AddWithValue("@ReferenceProduit", SafeString(dto.ReferenceProduit));
                        command.Parameters.AddWithValue("@QuantiteVoulue", SafeDecimal(dto.QuantiteVoulue));
                        command.Parameters.AddWithValue("@QuantiteFabriquee", SafeDecimal(dto.QuantiteFabriquee));

                        DateTime dateToUse = dto.DateDebut != default(DateTime) ? dto.DateDebut : DateTime.Now;
                        command.Parameters.AddWithValue("@DateDebut", dateToUse.ToString("yyyyMMdd"));

                        connection.Open();

                        using (SqlDataReader reader = command.ExecuteReader())
                        {
                            if (reader.Read())
                            {
                                int estInvalide = Convert.ToInt32(reader["EstInvalide"]);
                                string codeErreur = reader["CodeErreur"].ToString();
                                quantiteTotaleRealisee = Convert.ToDecimal(reader["QuantiteRealisee"]);
                                quantitePrevue = Convert.ToDecimal(reader["QuantitePrevue"]);
                                quantiteRestante = Convert.ToDecimal(reader["QuantiteRestante"]);
                                statutCalculer = reader["StatutFinal"].ToString();
                                dateLancementRaw = reader["DateLancement"] != DBNull.Value ? reader["DateLancement"].ToString() : "";

                                if (estInvalide == 1 && codeErreur == "OBJECTIF_ATTEINT")
                                {
                                    return Ok(new
                                    {
                                        success = false,
                                        message = "L'objectif de fabrication est déjà atteint pour cet Ordre de Fabrication !",
                                        numOF = dto.NumOF,
                                        quantiteRealisee = quantiteTotaleRealisee,
                                        quantitePrevue = quantitePrevue,
                                        quantiteRestante = quantiteRestante,
                                        statut = statutCalculer,
                                        dateLancement = FormatDateErp(dateLancementRaw)
                                    });
                                }

                                if (estInvalide == 1 && codeErreur == "DEPASSEMENT")
                                {
                                    return Ok(new
                                    {
                                        success = false,
                                        message = $"La quantité déclarée ({dto.QuantiteFabriquee}) dépasse la quantité restante à fabriquer ({quantiteRestante}).",
                                        numOF = dto.NumOF,
                                        quantiteRealisee = quantiteTotaleRealisee,
                                        quantitePrevue = quantitePrevue,
                                        quantiteRestante = quantiteRestante,
                                        statut = statutCalculer,
                                        dateLancement = FormatDateErp(dateLancementRaw)
                                    });
                                }
                            }
                        }
                    }
                }

                string messageReponse = statutCalculer == "S"
                    ? "Objectif de fabrication atteint ! Lancement historisé et Stock mis à jour."
                    : $"Lancement historisé ! Reste à fabriquer : {quantiteRestante} unité(s). Stock mis à jour.";

                return Ok(new
                {
                    success = true,
                    message = messageReponse,
                    numOF = dto.NumOF,
                    quantiteRealisee = quantiteTotaleRealisee,
                    quantitePrevue = quantitePrevue,
                    quantiteRestante = quantiteRestante,
                    statut = statutCalculer,
                    dateLancement = FormatDateErp(dateLancementRaw)
                });
            }
            catch (Exception ex)
            {
                return InternalServerError(new Exception("Erreur serveur SQL : " + ex.Message));
            }
        }

        // 🔍 3. GET: api/produit/stock/DV441C10441
        [HttpGet]
        [Route("stock/{codeArticle}")]
        public IHttpActionResult GetStockArticle(string codeArticle)
        {
            if (string.IsNullOrWhiteSpace(codeArticle))
            {
                return BadRequest("Le code article est obligatoire.");
            }

            try
            {
                decimal stockPhysique = 0m;

                using (SqlConnection connection = new SqlConnection(connectionString))
                {
                    string query = @"
                        DECLARE @TotalRealise DECIMAL(18,4) = 0;

                        SELECT @TotalRealise = ISNULL(SUM(PRCNQTEPRO), 0)
                        FROM PRODUCT
                        WHERE PRKTSOC = '100' AND PRCTCODEPF = @CodeArticle;

                        IF EXISTS (SELECT 1 FROM STDEPLOT WHERE DPKTSOC = '100' AND DPKTCODART = @CodeArticle AND DPKTDEPOT = '001')
                        BEGIN
                            UPDATE STDEPLOT 
                            SET DPCNSTOPHY = @TotalRealise 
                            WHERE DPKTSOC = '100' AND DPKTCODART = @CodeArticle AND DPKTDEPOT = '001';
                        END
                        ELSE IF (@TotalRealise > 0)
                        BEGIN
                            INSERT INTO STDEPLOT (DPKTSOC, DPKTCODART, DPKTCOMART, DPKTNUMLOT, DPKTCODENR, DPKTCODMPL, DPKTDEPOT, DPCNSTOPHY, DPCNRESFER, DPCNENCOUR)
                            VALUES ('100', @CodeArticle, '', '', '', '', '001', @TotalRealise, 0, 0);
                        END

                        SELECT TOP 1 ISNULL(DPCNSTOPHY, 0) AS StockPhysique
                        FROM STDEPLOT
                        WHERE DPKTSOC = '100' AND DPKTCODART = @CodeArticle AND DPKTDEPOT = '001';";

                    using (SqlCommand command = new SqlCommand(query, connection))
                    {
                        command.Parameters.AddWithValue("@CodeArticle", SafeString(codeArticle));
                        connection.Open();

                        object result = command.ExecuteScalar();
                        if (result != null && result != DBNull.Value)
                        {
                            stockPhysique = Convert.ToDecimal(result);
                        }
                    }
                }

                return Ok(new
                {
                    success = true,
                    codeArticle = codeArticle.Trim(),
                    societe = "100",
                    depot = "001",
                    stockPhysique = stockPhysique,
                    existeEnStock = true
                });
            }
            catch (Exception ex)
            {
                return InternalServerError(new Exception("Erreur lors de la consultation du stock : " + ex.Message));
            }
        }

        // 🔎 4. GET: api/produit/recherche?query=230
        [HttpGet]
        [Route("recherche")]
        public IHttpActionResult RechercherProduit([FromUri] string query = "")
        {
            if (string.IsNullOrWhiteSpace(query))
            {
                return Ok(new List<object>());
            }

            try
            {
                var resultats = new List<object>();

                using (SqlConnection connection = new SqlConnection(connectionString))
                {
                    string sqlQuery = @"
                        SELECT DISTINCT TOP 10 
                            PRKTNUMERO COLLATE database_default AS NumOF,
                            PRCTCODEPF COLLATE database_default AS ReferenceProduit
                        FROM PRODUCT
                        WHERE PRKTSOC = '100' 
                          AND (PRKTNUMERO LIKE @Query + '%' OR PRCTCODEPF LIKE @Query + '%')
                        
                        UNION
                        
                        SELECT DISTINCT TOP 10 
                            TEMPSNUM COLLATE database_default AS NumOF,
                            TEMPSCODPF COLLATE database_default AS ReferenceProduit
                        FROM ZTEMPSPROD
                        WHERE TEMPSNUM LIKE @Query + '%' OR TEMPSCODPF LIKE @Query + '%';";

                    using (SqlCommand command = new SqlCommand(sqlQuery, connection))
                    {
                        command.Parameters.AddWithValue("@Query", SafeString(query));
                        connection.Open();

                        using (SqlDataReader reader = command.ExecuteReader())
                        {
                            while (reader.Read())
                            {
                                resultats.Add(new
                                {
                                    numOF = reader["NumOF"].ToString().Trim(),
                                    referenceProduit = reader["ReferenceProduit"].ToString().Trim()
                                });
                            }
                        }
                    }
                }

                return Ok(resultats);
            }
            catch (Exception ex)
            {
                return InternalServerError(new Exception("Erreur lors de la recherche : " + ex.Message));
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

        private string SafeString(string input)
        {
            return string.IsNullOrWhiteSpace(input) ? "" : input.Trim();
        }

        private decimal SafeDecimal(decimal input)
        {
            return input;
        }
    }
}