# Hesap Makinası

macOS menü çubuğunda yaşayan, masaüstü tipi (ofis) hesap makinesi. Tuş dizilimi klasik 12 haneli
masa hesap makinelerine benzer; sayı biçimi ve para birimi Türkçedir.

<p align="center">
  <img src="docs/gorsel/gumus.png" width="400" alt="Gümüş tema: hesap makinesi ve yanında hesap fişi (VEK tev dökümüyle)">
  <img src="docs/gorsel/grafit.png" width="400" alt="Grafit tema: koyu gövde, negatif LCD, tutarın yazıyla gösterimi">
</p>

- **Yalnızca menü çubuğunda** görünür — Dock'ta ve ⌘Tab listesinde yer almaz.
- **Sabitlenebilir** — iğne düğmesiyle tüm pencerelerin (tam ekran uygulamalar dâhil) üstünde kalır,
  istediğiniz yere sürüklenir; başka bir uygulamada çalışırken tek tıkla tuşlarına basılır.
- **Hesap fişi** — yapılan işlemler yan tarafta yazarkasa fişi gibi birikir.
- **Kolay kopyalama** — ekrana tıklayın, sonuç panoda.
- **Vekâlet neti** — `VEK` ve `VEK tev` tuşları, KDV dâhil vekâlet ücretinden hesaba yatacak net tutarı verir.
- **Kompakt** — az yer kaplar; sabitken başka bir uygulamada çalışırken yarı saydamlaşır.
- **Kendini günceller** — GitHub'da yayımlanan yeni sürümü kendiliğinden indirip kurar.
- macOS 13 (Ventura) ve üzeri, Apple Silicon + Intel.

## Kurulum

1. Depodaki **Releases** bölümünden en son `HesapMakinasi-*.dmg` dosyasını indirin
   (sonraki sürümler kendiliğinden kurulur).
2. DMG'yi açıp **Hesap Makinası** simgesini **Uygulamalar** klasörüne sürükleyin.
3. Uygulamayı açın; menü çubuğunda küçük bir hesap makinesi simgesi belirir.

### İlk açılışta macOS uyarısı

Uygulama Apple Geliştirici Kimliği ile imzalanıp noter onayından geçirilmediği için macOS, internetten
indirilen kopyayı ilk açılışta engeller. Bir kereye mahsus şunlardan birini yapın:

- **Sistem Ayarları › Gizlilik ve Güvenlik** bölümünün en altındaki “Hesap Makinası” satırında
  **Yine de Aç** düğmesine basın, ya da
- Terminal'de şunu çalıştırın:

  ```bash
  xattr -dr com.apple.quarantine "/Applications/Hesap Makinası.app"
  ```

## Kullanım

| | |
|---|---|
| Simgeye **tıklama** | Hesap makinesini açar / kapatır |
| Simgeye **sağ tıklama** | Ayarlar menüsü |
| **⌃⌥H** | Her yerden aç / kapat (menüden değiştirilebilir) |
| Ekrana **tıklama** | Sonucu kopyalar |
| Ekrana **sağ tıklama** | Diğer biçimlerle kopyalar, yapıştırır |

### Tuşlar

Hesaplar masa hesap makinesindeki gibi **girildiği sırayla** yapılır: `2 + 3 × 4 =` → `20`.

| Tuş | İşlev |
|---|---|
| `C/AC` | Yazarken yalnızca girişi siler; tekrar basınca tüm hesabı sıfırlar |
| `▶` | Son rakamı siler |
| `+/−` | İşaret değiştirir |
| `00` | Çift sıfır |
| `=` | Sonuç; tekrar basıldıkça son işlemi yineler (`5 + 3 = =` → `11`) |
| `%` | `200 + 10 %` → `220` · `200 − 10 %` → `180` · `200 × 10 %` → `20` · `30 ÷ 60 %` → `50` |
| `%` sonra `+` / `−` | `1.000 × 20 %` ardından `+` → `1.200`, `−` → `800` |
| `MU` | Kâr marjı: `480 ÷ 25 MU` → `640` (maliyet 480, %25 marjlı satış fiyatı) · `180 − 150 MU` → `20` (% artış) |
| `VEK` | Vekâlet ücreti neti (tevkifatsız): `12.000` → `10.000` |
| `VEK tev` | Vekâlet ücreti neti (KDV tevkifatlı): `12.000` → `9.000` |
| `M−` `M+` | Bellekten çıkar / belleğe ekle (bekleyen işlemi de sonuçlandırır). Çağırmak için ekrandaki **M**'ye tıklayın ya da `R`; silmek için `⇧R` |
| `KDV+` | Ekrandaki tutara KDV ekler: `1.000` → `1.200` |
| `KDV−` | KDV dâhil tutardan KDV'yi ayırır: `1.200` → `1.000` |
| `%20` | KDV oranını seçer (%1, %10, %20 ya da özel) |

### Vekâlet ücreti (VEK tuşları)

Ekrandaki tutar **KDV dâhil vekâlet ücreti** kabul edilir; sonuç, hesaba yatacak **net tahsilattır**.
Formül [makbuz-ve-faiz-hesaplama](https://github.com/afatiht/makbuz-ve-faiz-hesaplama) deposundaki
serbest meslek makbuzu hesabıyla aynıdır:

| Kalem | Formül | 12.000 için |
|---|---|---|
| Brüt | Toplam ÷ (1 + KDV oranı) | 10.000 |
| KDV | Toplam − Brüt | 2.000 |
| Stopaj | Brüt × %20 | 2.000 |
| KDV tevkifatı (yalnızca `VEK tev`) | KDV × 5/10 | 1.000 |
| **Net (`VEK`)** | Toplam − Stopaj | **10.000** |
| **Net (`VEK tev`)** | Toplam − Stopaj − Tevkifat | **9.000** |

- Brüt, KDV, stopaj ve tevkifat tutarları fişe ayrı satırlar olarak yazılır; makbuz düzenlerken
  her satır tıklanıp kopyalanabilir.
- KDV oranı, tuş takımındaki oran düğmesinden (`%20`) gelir. Stopaj ayarlardan `%20` ya da
  “Stopaj Yok” seçilebilir (ör. stopaj uygulanmayan ödemeler).

### Türkçe sayı ve para biçimi

- Binlik ayırıcı nokta, ondalık ayırıcı virgül: `1.234.567,89`. Klavyede hem `,` hem `.` ondalık virgül yazar.
- Ondalık hesaplar tam yapılır (`0,1 + 0,2 = 0,3`).
- **Ondalık Basamak** ayarı: Serbest (F) ya da 0 / 2 / 3 / 4 hane (5/4 yuvarlama).
- Kopyalama biçimleri:

  | Biçim | Örnek |
  |---|---|
  | Biçimli | `1.234,56` |
  | Sade | `1234,56` |
  | TL ile | `1.234,56 TL` |
  | ₺ ile | `₺1.234,56` |
  | Yazıyla | `bin iki yüz otuz dört Türk lirası elli altı kuruş` |
  | Yazıyla (bitişik) | `binikiyüzotuzdört Türk lirası ellialtı kuruş` |
  | Rakam ve yazıyla | `1.234,56 TL (binikiyüzotuzdört Türk lirası ellialtı kuruş)` |

- Yapıştırma (`⌘V`) şu biçimleri tanır: `1.234,56` · `1234,56` · `₺1.234,56` · `1.234,56 TL` ·
  `1,234.56` · `(1.234,56)`.

### Hesap fişi

- Her işlem fişe satır satır yazılır; sonuçlar kalın, eksi tutarlar kırmızıdır.
- Bir satıra **tıklayınca** değeri kopyalanır; **sağ tıkla** ekrana geri alınır ya da satır silinir.
- Üstteki düğmelerle fişin tamamı düz metin olarak kopyalanır ya da temizlenir.
- Fiş ve bellek, uygulama kapatılıp açıldığında korunur.

### Klavye kısayolları

| Kısayol | İşlev |
|---|---|
| `0–9` `,` `.` | Rakam ve ondalık virgül |
| `+` `-` `*` `/` | Dört işlem (`x` de çarpar) |
| `↩` ya da `=` | Eşittir |
| `%` | Yüzde |
| `⌫` | Son rakamı sil |
| `Esc` ya da `C` | Sil; tekrar basınca tümünü sil; boşken pencereyi kapatır |
| `⌥-` | İşaret değiştir |
| `K` / `⇧K` | KDV ekle / KDV ayır |
| `V` / `⇧V` | Vekâlet neti (`VEK`) / tevkifatlı (`VEK tev`) |
| `R` / `⇧R` | Belleği çağır / belleği sil |
| `⌘C` | Sonucu kopyala |
| `⇧⌘C` | Sade kopyala (`1234,56`) |
| `⌥⌘C` | TL ile kopyala (`1.234,56 TL`) |
| `⌘V` | Panodaki sayıyı yapıştır |
| `⌘P` | Sabitle / bırak |
| `⌘T` | Fişi göster / gizle |
| `⌘K` | Fişi temizle |
| `⌘W` | Pencereyi kapat |

### Ayarlar (simgeye sağ tık ya da `⋯` düğmesi)

Ondalık basamak · KDV oranı · vekâlet stopajı · kopyalama biçimi · “=” sonrası otomatik kopyalama ·
boyut (Kompakt / Orta / Büyük) · tema (Sistemle Uyumlu / Gümüş / Grafit) · sabitken odakta değilse
saydamlaşma · LCD ya da modern rakamlar · tutarı yazıyla gösterme · sonucu menü çubuğunda gösterme ·
genel kısayol · oturum açılışında başlatma · güncellemeler.

### Otomatik güncelleme

Uygulama açılışta ve birkaç saatte bir depodaki en son sürümü denetler. Yeni sürüm varsa DMG'yi
indirir, SHA-256 özetini ve paket imzasını doğrular; hesap makinesi kullanılmıyorken (panel kapalıyken
ya da birkaç dakikadır tuşa basılmamışken) kendini yenisiyle değiştirip yeniden başlar. Fiş ve bellek
korunur. Durum, **Ayarlar › Güncellemeler** altında görünür; oradan elle de denetlenebilir ya da
otomatik güncelleme kapatılabilir.

- Otomatik kurulum için uygulama **Uygulamalar** klasöründe olmalıdır.
- **Depo özel (private) ise** indirme için kimlik gerekir. İki yol var:
  1. Depoyu herkese açık yapmak (hiçbir ayar gerekmez), ya da
  2. GitHub › Settings › Developer settings › *Fine-grained tokens* bölümünden yalnızca bu depo için
     **Contents: Read-only** yetkili bir anahtar oluşturup **Güncellemeler › Özel Depo Erişim Anahtarı…**
     alanına yapıştırmak (her Mac'te bir kez).

## Geliştirme

Proje saf Swift Package Manager paketidir; Xcode projesi gerekmez.

```
Sources/HesapCore        Hesap motoru, Türkçe sayı biçimi, yazıyla tutar, fiş modeli (AppKit'ten bağımsız)
Sources/HesapMakinasi    Menü çubuğu uygulaması (AppKit + SwiftUI)
Tests/HesapCoreTests     Çekirdek testleri
Resources                Info.plist, uygulama simgesi, DMG arka planı ve tasarım kaynakları
scripts                  Derleme ve paketleme betikleri
```

```bash
swift test                 # çekirdek testleri
./scripts/build-app.sh     # build/Hesap Makinası.app
./scripts/make-dmg.sh      # build/HesapMakinasi-<sürüm>.dmg
```

Her gönderimde GitHub Actions (`.github/workflows/build.yml`) testleri çalıştırır, uygulamayı
derler, duman testini çalıştırır ve DMG'yi *artifact* olarak yükler. **Varsayılan dala yapılan her
gönderim, duman testi geçerse otomatik olarak yeni bir sürüm (GitHub Release) yayımlar** ve kurulu
uygulamalar bunu kendiliğinden alır. Sürüm numarası `VERSION` dosyasındaki `ana.alt` ile işleme
(commit) sayısından oluşur (`1.1.42`). Yalnızca derleyip yayımlamamak için işleme iletisine
`[skip release]` yazın.

Simge ve DMG arka planı `Resources/design` altındaki HTML kaynaklarından
`node scripts/render-assets.js` ile üretilir (çıktılar depoya işlenmiştir).

### Otomatik denetimler

- `swift test`: hesap motoru, Türkçe sayı biçimi/ayrıştırma, yazıyla tutar ve fiş metni.
- `HesapMakinasi --snapshot <klasör>`: arayüzü pencere açmadan PNG olarak çizer (yukarıdaki görseller böyle üretildi).
- `scripts/ci/smoke-test.sh`: CI'da uygulamayı gerçekten açar; gerçek klavye ve fare olaylarıyla
  açılış, hesaplama, VEK tuşları, bellek, kopyalama/yapıştırma, fiş, sabitleme, genel kısayol ve menüyü
  denetler. Ardından yerel bir sürüm sunucusuyla otomatik güncellemeyi uçtan uca sınar
  (indir → doğrula → kur → yeniden başlat).

Olay sırasını incelemek gerekirse geliştirici günlüğü açılabilir:

```bash
defaults write com.afatiht.hesapmakinasi debugLogPath /tmp/hesap.log
```
