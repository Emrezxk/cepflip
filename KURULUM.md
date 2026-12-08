# CepFlip – iPhone'a kurulum (Windows'tan, Mac olmadan)

## 1. Uygulamayı bulutta derle (GitHub)
1. https://github.com adresinde hesap aç (ücretsiz).
2. Sağ üst **+ → New repository** → ad: `CepFlip` → **Public** (sınırsız ücretsiz derleme) → Create.
3. Bu klasörü o depoya gönder (Claude bunu senin için yapabilir).
4. Depoda **Actions** sekmesi → "iPhone IPA derle" → yeşil tik olunca (≈5 dk) altta **CepFlip-ipa** dosyasını indir, zip'ten çıkar → `CepFlip.ipa`.

## 2. PC'yi hazırla
1. **iTunes** – Microsoft Store sürümü DEĞİL, Apple sitesindeki Windows sürümü (64-bit).
2. **Sideloadly** – https://sideloadly.io

## 3. USB ile iPhone'a yükle
1. iPhone'u kabloyla tak, telefonda **"Bu bilgisayara güven"** → Güven.
2. Sideloadly'yi aç → iPhone'un listede görünmeli.
3. `CepFlip.ipa` dosyasını Sideloadly'ye sürükle.
4. **Apple ID** kutusuna kendi Apple kimliğini yaz → **Start** → şifreyi Sideloadly'ye sen gir
   (öneri: ana hesabın yerine ikinci bir ücretsiz Apple ID kullan).
5. iPhone'da:
   - **Ayarlar → Gizlilik ve Güvenlik → Geliştirici Modu → Aç** (telefon yeniden başlar).
   - **Ayarlar → Genel → VPN ve Aygıt Yönetimi** → kendi Apple ID'ne dokun → **Güven**.
6. CepFlip'i aç, Bluetooth iznine "İzin Ver" de.

## Bilinmesi gerekenler
- Ücretsiz Apple ID ile yüklenen uygulama **7 günde bir** sona erer → Sideloadly ile tekrar "Start" demen yeterli.
- **Bluetooth** sekmesi ücretsiz hesapla çalışır.
- **NFC** için Apple, ücretsiz hesaplara izin vermeyebilir. Uygulama "NFC kapalı" derse, NFC için yıllık 99$'lık
  Apple Developer hesabı gerekir.
- Sadece kendi cihaz ve kartlarında kullan.
