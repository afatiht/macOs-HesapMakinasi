## Kurulum

1. `HesapMakinasi-*.dmg` dosyasını indirip açın.
2. **Hesap Makinası** simgesini **Uygulamalar** klasörüne sürükleyin.
3. Uygulamayı açın. Menü çubuğunda (saatin yanında) küçük bir hesap makinesi simgesi belirir.

### İlk açılışta macOS uyarısı

Uygulama Apple Geliştirici Kimliği ile imzalanmadığı için macOS ilk açılışta engeller. Bir kereye mahsus:

- **Sistem Ayarları › Gizlilik ve Güvenlik** bölümüne gidin, en altta görünen
  “Hesap Makinası” satırındaki **Yine de Aç** düğmesine basın.
- Ya da Terminal'de şunu çalıştırın:

  ```bash
  xattr -dr com.apple.quarantine "/Applications/Hesap Makinası.app"
  ```

Bu sürümden itibaren uygulama kendini günceller: yeni sürümler kendiliğinden indirilip kurulur
(depo özelse **Ayarlar › Güncellemeler › Özel Depo Erişim Anahtarı…** gerekir).

## Öne çıkanlar

- Menü çubuğunda çalışır; Dock'ta yer kaplamaz.
- Masaüstü hesap makinesi tuş dizilimi: `+/−`, `▶`, `C/AC`, `00`, `%`, `MU`, `M−`, `M+`.
- `VEK` ve `VEK tev`: KDV dâhil vekâlet ücretinden hesaba yatacak net (stopaj ve 5/10 KDV tevkifatı).
- Kompakt boyut (Orta ve Büyük de seçilebilir); sabitken odakta değilse yarı saydam.
- Türkçe sayı biçimi (1.234.567,89), ₺ / TL ile kopyalama, tutarı yazıyla kopyalama.
- KDV ekleme ve ayırma tuşları (%1, %10, %20 ya da özel oran).
- Yanında hesap fişi: her satır tıklanınca kopyalanır, sağ tıkla ekrana geri alınır.
- Sabitleme: tüm pencerelerin üstünde, tam ekran uygulamaların üzerinde de kalır.
- Apple Silicon ve Intel Mac'lerde çalışır (macOS 13 ve üzeri).
