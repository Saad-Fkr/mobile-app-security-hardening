using System;

namespace CAMI_APP.Models
{
    public class OrdreFabrication
    {
        public string NumOF { get; set; }        // Correspondra à TEMPSNUM
        public string Produit { get; set; }      // Correspondra à TEMPSCODPF
        public double QteLancee { get; set; }    // Correspondra à TEMPSQTECDE
        public double QteFabriquee { get; set; } // Ce qu'on va incrémenter au scan
        public string Client { get; set; }       // On mettra une valeur par défaut
        public string DateLancement { get; set; } // 🟢 Parfait !
    }
}