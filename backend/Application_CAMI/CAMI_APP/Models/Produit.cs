using System;

namespace CAMI_APP.Models
{
    public class Produit
    {
        public int Id { get; set; }
        public string NumOF { get; set; } = "";
        public string ReferenceProduit { get; set; } = "";
        public decimal QuantiteVoulue { get; set; }
        public decimal QuantiteRealisee { get; set; }
        public decimal QuantiteFabriquee { get; set; }
        public string Statut { get; set; } = "";
        public DateTime DateDebut { get; set; }
    }

    // Classe DTO pour recevoir la requête depuis Flutter
    public class DemarrageProductionDto
    {
        public string NumOF { get; set; } = "";
        public string ReferenceProduit { get; set; } = "";
        public decimal QuantiteVoulue { get; set; }
        public decimal QuantiteFabriquee { get; set; }
        public string Statut { get; set; } = "";
        public DateTime DateDebut { get; set; }
    }
}