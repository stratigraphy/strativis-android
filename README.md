# Strativis for Android

Draw publication-ready sedimentary logs in the field, on your phone and fully offline.

<img src="fastlane/metadata/android/en-US/images/phoneScreenshots/1.png" width="220"> <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/2.png" width="220"> <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/4.png" width="220">

* Log bed by bed: add beds anywhere, drag to reorder, with a mini preview of each bed.
* About 190 sedimentological symbols, 70 lithology patterns, relief column, rounded beds and shaped contacts.
* Lithology colours: schemes, a rock-colour chart (approximate Munsell), a colour wheel or a colour picked from an outcrop photo.
* Print-ready PDF at true vertical scales, with title block and automatic legend.
* Export sections for R (Strativis, StratigrapheR, WaverideR and other packages), JSON projects and CSV.
* No account, no adverts, no tracking. Your data stays on your phone.

## Download

* **GitHub:** the APK under [Releases](../../releases). Allow "Install unknown apps" for your browser when Android asks.
* **F-Droid:** [f-droid.org/packages/org.strativis.app](https://f-droid.org/packages/org.strativis.app/) (after the F-Droid review).
* **Google Play:** coming soon.

Install from one source only: the versions are signed with different keys, so you cannot update one with another without uninstalling first (export your sections before uninstalling).

## How it works

The app is a small Java wrapper (`app/src/main/java`) around a web interface (`app/src/main/assets/www`). The logs are drawn by `app/src/main/assets/www/engine/`, a JavaScript port of the R packages **lithoglyph** and **Strativis** (currently in development, built on the CRAN package **StratigrapheR**, Wouters et al. 2021, *The R Journal* 13(2): 153–178). It gives the same logs and PDF files as the R packages, without R on the phone, and needs no internet connection.

* `engine/rgfx.js`: the part of R base graphics the code uses, with a canvas backend (preview) and a vector PDF writer.
* `engine/lg_*.js`: lithoglyph (patterns, colours, symbols, beds, relief, log columns).
* `engine/sv_*.js`: Strativis (projects, page layout, legend, export for R).
* `tools/make_metrics.R`: generates the font metrics in `engine/metrics.js`.

## Building

Open this folder in Android Studio (JDK 17 or newer, Android SDK 36) and build the `directRelease` variant, or from a terminal:

```
./gradlew assembleDirectRelease
```

Build variants: `direct` (this repository's releases, with the donation link) and `play` (Google Play).

## Author and support

Dr Michiel Arts, Sedimentary Petrology, Department of Geology, Université de Liège (ULiège), Belgium.

Strativis is free. If it helps your fieldwork or publications, you can support its development: [paypal.me/stratigraphy1](https://paypal.me/stratigraphy1).

## Scientific conventions and references

Strativis implements established sedimentological, stratigraphic and structural-geology standards:

* **Graphic logging legend & column architecture:** Sedimentology Division, Department of Earth Sciences, Utrecht University, *Legend for Logging and Description of Sedimentary Sequences* ("Sedimentology Utrecht" logging manual, Columns I–XI); Nichols, G. (2009), *Sedimentology and Stratigraphy* (2nd ed., Wiley-Blackwell); Tucker, M. E. (2011), *Sedimentary Rocks in the Field* (4th ed., Wiley-Blackwell).
* **Grain-size, carbonate texture, turbidite & trace-fossil classifications:** Udden (1914), Wentworth (1922) and Krumbein (1934, $\phi$ scale) for clastic grain sizes; Dunham (1962, AAPG Memoir 1) and Embry & Klovan (1971, *Bull. Can. Petrol. Geol.* 19: 730–781) for carbonate depositional textures; Bouma (1962, Elsevier) for turbidite divisions ($T_a$–$T_e$); Martinsson (1965, *GFF* 87: 182–227; 1970, *Geol. J.* Spec. Issue 3: 323–330) for trace-fossil toponomy (*epichnia*, *endichnia*, *hypichnia*, *exichnia*).
* **Rock colour, stratigraphy, stereonet & directional statistics:** GSA *Rock-Color Chart* (Goddard et al. 1948; rev. 1991, Munsell designations matched in CIE 1976 $L^*a^*b^*$ space); IUGS *International Stratigraphic Guide* (Salvador 1994); Schmidt (1925) lower-hemisphere equal-area stereonet; Fisher (1993) and Mardia & Jupp (2000) circular/spherical vector statistics; Compton (1985) and Ragan (2009) true stratigraphic thickness along inclined traverses.
* **Drawing engine & cyclostratigraphic R ecosystem:** JavaScript port of the R packages **lithoglyph** and **Strativis** (Arts, in development, not yet on CRAN; `https://github.com/stratigraphy/strativis-android`), built on **StratigrapheR** (Wouters, Da Silva, Boulvain & Devleeschouwer 2021, *The R Journal* 13(2): 153–178, `doi:10.32614/RJ-2021-039`), with direct export and analysis bridges for the CRAN packages **WaverideR** (Arts 2023; Arts et al. 2024, *Frontiers in Earth Science* 12: 1357751, `doi:10.3389/feart.2024.1357751`), **astrochron** (Meyers 2014) and **DecomposeR** (Wouters et al. 2022, *Earth-Science Reviews* 225: 103894, `doi:10.1016/j.earscirev.2021.103894`).

When you publish a log or dataset made with Strativis, please cite Strativis, StratigrapheR and the relevant methodological references above.

## Licence

GPL-3.0-or-later, see [LICENSE](LICENSE).
