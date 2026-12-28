# Degisiklik gunlugu

Bu dosya motorun surumler arasinda **kullanici icin ne degistigini** anlatir:
hangi komut geldi, hangi davranis duzeldi, neyi bir daha eskisi gibi
yazamazsin. Ic kod ayrintisi burada degil, commit gecmisinde durur.

Kurulum ve komut referansi icin [kurulum/KILAVUZ.md](kurulum/KILAVUZ.md),
genel bakis icin [README.md](README.md).

## Surum numaralandirma

`MAJOR.MINOR.PATCH`:

- **MINOR** (`1.0.0` -> `1.1.0`): yeni ozellik ya da yeni komut.
- **PATCH** (`1.0.0` -> `1.0.1`): duzeltme turu. Yeni komut gelmez; sessizce
  yanlis davranan seyler duzelir. Kirici bir degisiklik yine de cikabilir ve
  o zaman ilgili surumun altinda **Kirici degisiklikler** basligiyla isaretlenir.

Surum damgasi vault kokundeki `.beyin-version` dosyasindadir; `beyin durum`
onu ve yayindaki surumu birlikte basar.

---

## 1.16.12

- Beyin klasoru disindaki projelerde onceki oturumun "nerede kaldim" notu yeniden metniyle gelir; eskiden yalniz "1 hedefsiz aktarim" yazip kapaniyordu. Sikistirma ya da devam sonrasi oturum kendi notunu harcamaz.
- Claude'dan Claude'a yazilan mesaj yazan oturuma geri donmez. Arac sirasinda gosterilen yanit kapanir, baska oturuma ikinci kez gitmez.
- Baglam dolu uyarisi gercek pencereye gore hesaplanir (Codex kaydi, Claude `autoCompactWindow`); Codex oturumlari da artik uyari alir.
- Kanca yarida iptal edilirse mesaj "teslim edildi" sayilip kaybolmaz.
- Koruma `kill 1 2` ve `Stop-Process 1,2` komutlarindaki butun surec numaralarina bakar.
- Kullanici adi olmayan baglanti adreslerindeki parola da maskelenir.
- Model hata metni dondururse oturum ozeti diye kaydedilmez.
- Gece derlemesi: buyuyen gunun yalniz yeni kismi modele gider (eskiden butun gun yeniden gidiyordu). Tavana takilan not kaybolmaz, sonraki kosuda yazilir. Model limiti dolunca is durur ve sonra devam eder.
- `beyin yedek`: yarim kalan eski yedekler birikmez. `beyin gom` ayni anda iki kez kosmaz.
- Ortak Codex: Codex kapaliyken yazilan son 12 saatin mesajlari acilista teslim edilir, ayni mesaj iki kez gelmez, servis tek kopya calisir. Acilamazsa nedeni ekrana yazilir. Codex guncellenince servis kendini yeniler.
- `beyin aktar -Yanit`: yanit once soruyu soran oturuma gider; o oturum baska klasorde calismis olsa da metni gorunur.
- Codex isci kanali: kullanim limiti dolunca gorev saklanir ve limit acilinca surer; onay bekleyen isci icin bildirim gelir.
- `beyin takim`: bir iscisi gecemeyen kosunun raporlari da aktarilir; dusen isin onayi iptal edilir.
- `yanlis`/`eskimis` isaretledigin not, gece baglanti guncellemesinden sonra da isaretli kalir.
- `beyin doktor` kurulu kopyalarin eski kaldigini soyler (cozum: `beyin kur`). `beyin guncelle` senin degistirmedigin korumali dosyalari da gunceller.
- `beyin al` mesgul derleyici yuzunden odenmis ciktiyi atmaz. Kullanici yolu temizligi macOS, Git Bash ve WSL yollarini da tanir.

## 1.16.11

- Tek kullanimlik onay ayni anda gelen iki komutta iki kez kullanilamaz (oku ve isaretle tek kilit altinda).
- `beyin merkez`: tam o anda biten ya da yavas acilan is "yarim kaldi" sayilip kuyrugu dusurmez.

## 1.16.10

- Codex'te Node istem kancasi da baglam tavanina uyar; sigmayan aktarim okundu sayilmaz, bir kez sayi olarak bildirilir.
- Codex maliyeti: yazilmakta olan yarim sayac satiri atlanmaz, onbellek jetonu girdiyi asamaz.
- Gece derlemesi not icindeki kod bloklarini ve satir ici kodu link sanip degistirmez.
- `beyin ortak` gunlugu 1 MB'ta doner, sinirsiz buyumez.

## 1.16.9

- `beyin al` kaynak listesindeki onceki girisleri silmez; "Index" baslikli kaynagin sayfasi listenin uzerine yazilmaz.
- `beyin doktor`: Codex'te onay bekledigi icin sessizce atlanan kancalari gosterir ("Codex kanca guveni").
- `beyin guncelle -GeriAl`: islem sirasinda silinen dosyayi geri getirmez, degisen kurulum kaydina dokunmaz.
- `beyin copcu-uygula` icinde git deposu, hicbir dalda olmayan commit ya da yok sayilan yerel dosya bulunan klasoru silmez.
- Not bakimi, arsivlenen nota benzer adli canli notun indeks satirini dusurmez; tablodan baglanan notu olu saymaz. Sema gocu UTF-8 olmayan notu atlar.
- `beyin kullanim`: okunamayan ya da cok buyuk dokum "not kullanilmadi" sayilmaz.
- Codex'in betik icinden yaptigi web ve MCP cagrilari da oturumu "dusuk guven" yapar.
- Klasor adinda `&`, `+`, `#`, `[ ]` gibi isaret olan projeye devir ve hedefli mesaj ulasir; gunluk logda proje adi dogru okunur.
- Pano brifingi yazilamazsa sonraki kosu yeniden dener. Boyut sinirinda kesilen UTF-8 kaynak bozulmaz. `BEYIN_KAPASITE_MIN_RAM_GB` ondalik virgulu kabul eder.
- Koseli parantezli klasorde arka plan betikleri baslar; model 429 yaniti kota hatasi sayilir.
- Gece derlemesi okunamayan (kilitli) gunu ve kesik model ciktisini islenmis saymaz. Gecersizlik tarihi gibi ek alan tasiyan not guncellenir; ayni gun icin bosa model cagrisi yapilmaz.
- 64 MB ustu ya da taranamayan oturum da "dusuk guven" isareti alir. Bosluklu kullanici klasoru gunluge yazilmaz.
- Claude'da `onayla TASK-..`, `takim baslat ..` onaylari (tirnakli, cok satirli mesaj dahil) kaydedilir.
- `beyin merkez`: kuyruk iptalinde takim onayi da geri alinir; onay penceresi cizilemeyecek kadar dar terminalde onay tusu calismaz.
- Yayin taramasi okuyamadigi dosyada durur; dosya adini, ikili uzantili metni, Markdown ve JSON bicimli yollari da tarar.
- `beyin ara` not icindeki terminal kacis dizilerini basmaz. Acilistaki pano, indeks ve kart metni maskelenir ve sinirlanir.
- Acilis metni kisaldi: uzun doktor komutu yerine `beyin doktor`; devam edilen oturumda gereksiz "dusuruldu" satiri yok.
- Motorun kendi yazdigi devir ozeti bekleyen Claude oturumunu uyandirmaz (her uyandirma tam bir model turuydu). Oturumun kendi aktarimi kendisine donmez.
- Tam klasor yoluyla hedeflenen aktarim ayni adli baska klasordeki oturuma gosterilmez; alt klasorler eslesir.
- `beyin denetle -Derin` model hatasinda 1 ile cikar; zamanli gorev hatayi gorur.
- `beyin ortak ac`: servis yeni acilirken "hazir degil" deyip cikmaz, hazir olmasini bekler. Codex acilirken hata verirse pencere kapanmaz, neden okunur.
- Arka plan ozetleri kullanicinin kurallarini ve beceri listesini yuklemez: ayni istem ~10.900 yerine ~5.200 jeton (olculdu). Giris, saglayici, vekil, telemetri ya da saklama ayari `settings.json`'dan gelen kurulumda eski davranis surer; elle: `BEYIN_OZET_AYAR_KAYNAK=user,project,local`.
- Bekleyen ozet uyarisi nedeni olcerek yazar; butce bosken "tavan dolu" demez.
- Tam saniyeli zaman damgasi olan aktarim kaydi Node yolunda atlanmaz; sure dolunca genel aktarim sayisi kaybolmaz.

## 1.16.8 - 2026-12-26 - sessiz kayiplar ve ortak kanal

Guvenlik
- Sir maskesi JSON anahtarini (`"refresh_token": "..."`, ic ice tirnakli bicim dahil) ve buyuk harfli `SIFRE` / `GIZLI ANAHTAR` etiketlerini (noktali I) de maskeler; iki motorda ayni.
- Guvenilmeyen oturum blogu yalniz `### Oturum` basliginda bolunur: ozetin kendi ara basligi karantinayi atlatamaz.

Veri kaybi
- `beyin guncelle -GeriAl -KuruCalisma` artik hicbir sey yazmaz. Gercek geri alma, ezecegi ve silecegi dosyalari once `.state/geri-alma-oncesi/` altina kopyalar; kopya alinamazsa hic baslamaz.
- Yedek 260 karakteri asan yollari da alir; listelenemeyen klasor varsa "tam" isareti yazilmaz.
- Acilista gosterilen devir ve yanit, cikti verildikten sonra kapanir; gosterilen yanit Node yolunda da kapanir.
- Gece derlemesi basarisiz olursa gecikme uyarisi ve telafi bunu basari saymaz.
- `beyin kirp -Uygula` arsive yazamazsa asil dosyaya dokunmaz ve hata verir; eskiden arsivlenmemis bolumu silip "uygulandi" diyordu.
- `beyin al` ve yol temizleme, yazilamayan dosyayi basarili saymaz. Geri alma, silinemeyen dosyayi bildirir.
- Gece not baglama ve guncelleme, notun durum, gizlilik, saklama, gecersizlik tarihi gibi bilgilerini korur; eskiden sablona donduruyordu.
- Indeks, sema gocu ve skill raporu yazilamadiginda basari denmez.
- `beyin aktar dinle` art arda gelen aktarimlarin hepsini bildirir.

Komutlar
- `beyin kur`, `zamanla`, `kaldir` verilen `-Vault` degerini kullanir ya da acik hata verir.
- `beyin kaldir` Beyin'in butun kancalarini tanir; `CLAUDE_CONFIG_DIR` ve `CODEX_HOME` konumlarina bakar.
- Ice aktarma sinir disinda kalani soyler, tekrar calisinca kaldigi yerden surer. Arsivleme tasiyamadigi dosyada hata kodu verir.

Ipuclari ve doktor
- Node ipucu yolu kullanim sonmesini PowerShell ile ayni sirada uygular; soguma ve kayit yalniz gercekten gosterilen not icin yazilir.
- Yalniz gorev raporu kalan takim klasoru eski calisma kopyasi sayilmaz.

## 1.16.7 - 2026-12-26 - sessiz kayiplar ve ortak kanal

- Bekleyen ozet kaydi o an okunamazsa artik silinmez; bozuk kayit `.bozuk` adiyla saklanir ve siradaki isleri tutmaz. Ayni anda gelen yeni istek eski kayitla ezilmez.
- Uc denemede ozetlenemeyen oturum `beyin doktor` ciktisinda gorunur (onceki bolumu ozetlenmis olsa da). Kucuk model iki kez bicim disi yanit verirse son denemeyi daha guclu model (sonnet) yapar; bu deneme daha pahalidir.
- Vektor aramasi calismadiginda verilen ipucu icin en az iki nadir kelime tutmali. 24 konu disi soruda yanlis ipucu 9'dan 1'e indi, dogru notu bulma orani ayni kaldi. Esik ayni sorularla secildi; yeni orneklerle tekrar bakilacak. `beyin ara` degismedi.
- `beyin ortak ac` ana klasorden yazilinca Beyin klasorunde acilir. Okunamayan tek bir oturum digerlerine mesaj gitmesini durdurmaz. `beyin ortak durum` artik dosya olusturmaz.
- `beyin aktar -Proje` tam klasor yolu da kabul eder.
- Gece olcumu dustugunde gercek neden yazilir (once her durumda vektor puani gosteriliyordu).
- Codex raporu yazilinca proje klasorunde `reports.lock` kalmaz.
- Testler: `.state` altindaki calisma kopyasinda da bulunur ve gercek kasa verisi istemez.

## 1.16.6 - 2026-12-26 - daha az gurultu

- Kendiliginden eklenen "ilgili kavram" notu, ancak o soru icin diger notlardan belirgin bicimde one cikiyorsa verilir. 188 gercek mesajda eklenen not sayisi 275'ten 172'ye indi, dondurulmus olcumde dogru notu bulma orani ayni kaldi (0,969). Esik, elle isaretlenen 53 ornekte hem secildi hem olculdu; yeni orneklerle tekrar bakilacak. `beyin ara` sonuclari suzulmez.
- Codex kanali basina en cok bir acik bildirim kalir ve isi veren oturuma gider. Teslim edilemeyen bildirimi, kanal bosta kapaninca diger oturumlar da gorur; is takildigi icin kapanan kanalda bildirim `beyin aktar` ile gorulur.
- Testler artik arka planda gercek ozet ya da derleme baslatmaz.

## 1.16.5 - 2026-12-25 - veri kaybi, gizlilik ve hiz duzeltmeleri

- Cok uzun gunlerin gunlugu yarida kalmaz: islenen her bolum deneme sayacini sifirlar, sonradan buyuyen gun yeniden derlenir. Tavana takilan gunu `beyin derle-zorla` geri alir.
- Bekleyen oturum ozeti, ozetleyici yarida kapanirsa kaybolmaz; en cok 5 kez yeniden baslatilir.
- Uzun mesajlarin yalniz basi degil sonu da ozete girer. `<private>` bolumler ve sirlar kesimden once temizlenir; kisa mesajlardaki `<private>` metni kural adaylarina da yazilmaz.
- Ag kesintisinde yapilamayan cagri gunluk butceden dusmez.
- Sikistirma sonrasi acilis kancasi daha az is yapar: atilacak bloklar hic hesaplanmaz.
- Koruma: SSH anahtariyla baglanmak (yaygin yazimlar: `ssh -i <yol>`, `scp -i <yol>`, `rsync -e "ssh -i <yol>"`) artik gizli dosya okuma sayilmaz; bitisik `-i<yol>` ve `-o IdentityFile=` hala engelli; anahtari okumak ya da kopyalamak engelli kalir. `vault.txt` ve `beyin-launcher.ps1` kabuktan da degistirilemez.
- `beyin` komutu belgelenmis ama reddedilen bayraklari kabul eder: `aktar -elenen/-yarim/-dosya/-teslimtoken/-stdin`, `guncelle -kaynak`, `kur -killguard`.
- Kilavuz: eksik 14 ayar tabloya eklendi, kalan riskler yazildi.
- Basarisiz gece derlemesi gun ici yedek derlemeyi artik 24 saat susturmaz.
- Ayni dakikada yazilan kayitlar proje ozetinde yazilma sirasini korur.

## 1.16.4 - 2026-12-19 - hesap durumu ve kota hata sayilmaz

- Abonelik/odeme uyarisi ("payment is past due" gibi) artik motor arizasi sayilmaz; giris sorunu gibi ele alinir, butce iade edilir, `beyin doktor` kirmizi vermez.
- Zamanli kosu kota limitine takilip ertelendiginde bunu ayri bir KOTA/LIMIT satiri olarak yazar; hata gibi gorunmez.
- `beyin doktor`: gece dusen derleme ayni gun sonradan basariyla bittiyse eski hata kirmizi kalmaz.

## 1.16.3 - 2026-12-18 - test duzeltmesi

- Codex kanal testindeki zamanlama yarisi giderildi; "takilma denetimi" testi makine yogunken artik rastgele kirmizi vermez. Davranis degismedi.

## 1.16.2 - 2026-12-17 - doktor yanlis alarmi ve Codex ipuclari

- `beyin doktor`: icinde sifir hata olan karantina ozeti artik "motor logu" uyarisi vermez; ayni duzeltme oturum acilisindaki uyarida da gecerli.
- Codex oturumlarindaki ipuclari `beyin` yerine `beyin.cmd` yazar; PowerShell betik engeline takilmaz.
- Ortak Codex: adressiz aktarim artik yalniz gonderenin proje klasorundeki oturuma gider. O klasorde acik oturum
  yoksa baska projeye dusmez, oturum acilana kadar bekler. Alt ajan oturumlari hedef sayilmaz.
- `beyin ortak ac`: servis acildiktan sonra ajan dosyalari degistiyse servis kendini yeniler; eski uyarilar kalmaz.
  Acik pencere ya da suren is varsa yenilemez, ne yapilacagini yazar.

## 1.16.1 - 2026-12-17 - ortak ac ve doktor duzeltmeleri

- `beyin doktor`: not icindeki eski surum satiri ("Motor v1.10.5: ...") guncel surum sanilmaz; surum tutarliligi yanlis alarm vermez.
- Doktor testi yalniz powershell sureclerine bakar; ayni anda calisan baska programlar testi bozmaz.
- Aktarim kaydindaki git surumu makine yogunken bos kalabiliyordu; artik
  her zaman yazilir.
- `beyin ortak ac` artik servis kapaliysa onu kendisi baslatir; "hedef makine reddetti (os error 10061)" hatasi biter. Codex, servisin klasorunde degil komutu yazdigin proje klasorunde acilir. Servis penceresiz calisir, yanlislikla kapatilamaz (eski kurulumda bir kez `beyin ortak kur`).

## 1.16.0 - 2026-12-16 - saglam koruma, az gereksiz engel, Turkce harf duzeltmeleri

- Oturum basi kurallar: `80-memory/rules.md` uzunsa artik yarida kesilmez. Her kuralin ozu sirayla sigdirilir, boylece dosyanin sonundaki kurallar da oturuma girer.
- `beyin ruya -Dogrula <not>` artik calisir; betik bu bayragi taniyordu ama `beyin` komutu reddediyordu.
- Koruma: gizli dosya okuma engeli, hafiza karantinasi, hash zincirli gunluk ve dis yazma denetimi geldi. Dolayli cagriyla surec oldurme engellenir.
- Gereksiz engel azaldi: adinda `kill-` gecen dosyalar ve `.beyin` ayarlarini yalniz okumak artik engellenmez; siradan joker kullanimi tehlikeli sayilmaz.
- Aktarim: yeni metin eski kayda yutulmaz; eski kayit ancak yenisi yazilinca kapanir. Acilista elenen, yarim, kanit ve sonraki alanlari gorunur.
- Turkce: buyuk/kucuk harf eslesmeleri Windows dilinden etkilenmez; adinda Turkce harf olan kavram notu atilmaz, sade ada cevrilir.
- `beyin doktor` hizlandi (yaklasik 30 sn -> 16 sn), sir taramasi artik atlanmaz; bekleyen stash da gosterilir.
- `beyin merkez` paneli daha az islemci harcar: hizli yenileme yaklasik 700 ms -> 70 ms, tam yenileme 1.100 ms -> 420 ms islemci suresi. Canli panel saniyede en cok 4 kare cizer.
- `beyin takim` icin `fix` komutu; `beyin merkez` yenilendi; `zamanla`, `kur`, `kaldir` komutlarindaki cift `-Vault` hatasi duzeldi.
- Kurulum yalniz en yeni 3 `beyin.ps1` yedegini tutar, eskileri siler.
- Tek seferlik `claude -p` oturumlari bekleyicide asili kalmaz.

## 1.15.0 - 2026-12-14 - sade merkez, sessiz kayip yok, deneme tavani

- `beyin merkez` sadelesti: Genel sekmesi tek karar cumlesi, sende bekleyenler (en cok 4), su an calisanlar, tek satir sistem ve 5 olay; alt cubukta en cok 6 ipucu.
- Flush kuyrugu: basarisiz is 3 denemeden sonra duser; zaman asimi ve bos cikti butceyi yakmaz; yarim kalan kayit ve calisirken eklenen satir kaybolmaz.
- Aktarim teslimi: suresi dolan ya da eklenemeyen blok gosterildi sayilmaz, teslim hakki geri birakilir; makbuz yalniz gercek eklemede yazilir.
- `codex-kanal`: gec tamamlanan isler dogru kapanir; yeniden kullanilan PID eski sahibine baglanmaz.
- `beyin ortak`, oturum baslangic/bitis kancalari, doktor ve test-motor duzeltmeleri; yeni testler.

## 1.14.0 - 2026-12-13 - geri bildirim, derleme kurallari, guvenli yayin

- **Yeni komut: `beyin geribildirim <not> yanlis|eskimis|dogru`.** Kavram notu isaretlenir; yanlis/eskimis notlar geri getirmede geri duser (`-Liste`).
- Derleyici: zaten yazili bilgiyi tekrar yazmaz, kaynak guvenini isaretler, her nota `## Olgular` bolumu (3-8 atomik olgu) ekler; index'te kaybolan notlari arsive geri baglar.
- `beyin ruya` onerileri tipli: `Islem: ekle|guncelle|emekli|noop`, `Hedef`, zaman damgali dayanak.
- `beyin ortak`: hedefsiz aktarim yalniz gonderenin projesindeki oturumu uyandirir; `ortak ac` sistem/kullanici kok klasorunde acmayi reddeder; Codex `gpt-6-luna` + orta efor ile acilir (`BEYIN_ORTAK_MODEL`, `BEYIN_ORTAK_EFOR`).
- Yayin: CHANGELOG basligi zorunlu; paket temiz klasorde acilip surum, zorunlu dosyalar ve tum .ps1 ayristirmasi ile duman testinden gecer.
- Yeni `gorsel-tasarim` skill'i.
- Acilista kural adaylari: kullanici duzeltmeleri yakalanir, `80-memory/rules.md` icin aday olarak onerilir (yazma yine onayla).
- doktor, kullanim, geri-getirme-olc ve flush duzeltmeleri.

## 1.13.0 - 2026-12-12 - Claude-Codex ortak kanal

- **Yeni komut: `beyin ortak`.** Claude ve Codex birbirine insan postaci olmadan is verir. `ortak servis` yerel, jetonla korunan bir Codex app-server ve aktarim dagiticisi calistirir (oturum acilisinda "Beyin Ortak" gorevi); `ortak ac` o klasorde servise bagli Codex terminali acar. `-Kime codex -Proje <klasor>` aktarimi o klasordeki ortak Codex'te kendiliginden tur acar, Codex `-Yanit` ile doner; Claude tarafinda `ortak.mjs claude-bekle` Stop kancasi (asyncRewake) bosta oturumu yeni aktarimla uyandirir. Bosta jeton yok. Koruma: tek teslim, saatte 12 tavan + Windows bildirimi, Codex kendi yazdigini almaz, onay kapilari (commit/push/yayin/silme/kurulum) aktarimla acilmaz. Codex masaustu uygulamasi disaridan uyandirilamaz: ortak is icin terminal kullanilir.
- `gemini.ps1` ve belgelerden kullaniciya ozel klasor adi cikarildi; izinli klasor `BEYIN_GEMINI_IZINLI` ile verilir.

## 1.12.0 - 2026-12-10 - Gemini ile medya okuma

- **Yeni komut: `beyin gemini`** (kisa ad `agy`). Antigravity CLI uzerinden Gemini'ye video, ses, gorsel ve PDF okutur; kulak-goz skill'inin onune gizlilik kapisi ve makbuz koyar. Kasadaki, ajan ayar klasorlerindeki ve sir adli dosyalar hic gonderilmez; izinli klasor (`Desktop\yt`, `BEYIN_GEMINI_IZINLI`) disindaki dosya `-Onay` ister. `beyin gemini md <pdf>` PDF/gorsel/sesi maskeli bir Markdown nota cevirir; sonra `beyin al` ile kasaya alinir (`al` PDF ve ses okumuyordu). Model ciktisi iddiadir: harf, sayi ve tarih kaynaktan dogrulanir, video bulgulari `beyin gemini kare` ile.

## 1.11.0 - 2026-12-10 - ruya, guvenli guncelleme, dogrulanabilir yayin

- **Yeni komut: `beyin ruya`.** Onayli hafiza bakimi. Sectigin TEK projenin son kostan beri acilan oturumlarindan (Claude + Codex, arac ciktisi yok, sirlar maskeli) modelsiz bir ozet cikarir ve `00-inbox/ruya/` altinda bos bir inceleme notu acar. `ruya` skill'i ozeti vault ile karsilastirip kural adayi, eskiyen bilgi, kayda gecmemis karar ve unutulmus acik is onerir; hicbir not onaysiz degismez. `-Kapat` izi ilerletir, `-Temizle` vazgecer. Ilk kosu son 7 gune bakar. (Fikir: avenoxbeyin extras/ruya.)
- **`guncelle` elle duzenledigin motor dosyasini artik ezmez.** Kurulum sonrasi her gonderilen dosyanin SHA-256'si `.state\kurulum-manifest.json`'a yazilir. Guncellemede yerel ozeti manifestten farkli bir yonetilen dosya varsa hicbir sey yazilmaz, cakisan dosyalar listelenir ve cikis kodu 3 (`GUNCELLE_CAKISMA`) olur. `-Zorla` eski davranisi (yedekle + uzerine yaz) korur. `-Json` ciktisinda her zaman `cakismalar` alani var. Manifest yoksa (ilk guncelleme) davranis eskisi gibidir ve manifest yazilir.
- **Yarim guncelleme artik "GUNCEL" gorunmez.** `.beyin-version` dosyalar kopyalandiktan SONRA damgalanir; kopya ortasinda kesilen guncelleme bir sonraki kosuda tamamlanir.
- **`guncelle -Kaynak <klasor>`:** paketi GitHub yerine yerel klasorden alir (cevrimdisi kurulum ve testler icin).
- **`yayinla` paket + SHA-256 + surum etiketi.** Her yayin `<hedef>-paket\beyin-motor-<surum>.zip` ve yanina `sha256sum` bicimli `.sha256` uretir, depoyu `v<surum>` ile etiketler. Ayni surumun farkli icerikli paketi ezilmez, baska commit'i gosteren etiket tasinmaz: yayin cikis 3 ile durur (surumu artir). `-Gonder` push'tan sonra uzak `main`'i yerel HEAD ile karsilastirir. Checksum imza degildir; yalniz bozulmayi ve sessiz yeniden yayini yakalar.

## 1.10.11 - 2026-12-10 - codex-kanal inceleme duzeltmeleri, rol uyarisi

- **Hata olayi maskeleme.** Codex hata olaylari JSON'a yazilmadan once maskelenir; Bearer token kayda sizmaz.
- **Yan etkiden sonra yeniden deneme yok.** Bir arac cagrisi (mcp_tool_call dahil) yan etki biraktiysa ayni istem tekrar calistirilmaz.
- **Kesin tavan** bosta kalma sinirina yukseltilmez.
- **Yazilabilirlik on kontrolu** calisma klasorunun kendisini sinar.
- **Rollout yoklamasi** hata verirse dogrulanmis canli sonuc korunur (`belirsiz`).
- **Kota hatasi** yalniz son JSONL olayinda gecse de dogru siniflanir.
- **Ozetler** kesilmeden once tam metin uzerinden maskelenir.
- **Git disi klasorlerde** ilerleme dosya sistemi imzasiyla izlenir; kaybolan dosya imzayi bozmaz.
- **CLIXML** isaretcisi buyuk/kucuk harften bagimsiz bulunur.
- **`beyin codex ac`** `-Rol` verilmezse uyarir.
- Kanal testleri 110/110; 11 duzeltmenin her biri icin eski kodda dusen bir test var.

## 1.10.10 - 2026-12-10 - codex-kanal guvenilirlik, kota/konsolide duzeltmeleri, komut onerisi

- **codex-kanal ilerleme tabanli zaman asimi.** `Timeout` artik bosta kalma suresi (ilerleme yoksa); yeni `MaxTimeout`
  (3600 sn) kesin tavan, `ProgressProbeSeconds` (15 sn) ilerleme yoklamasi. `BEYIN_KANAL_TIMEOUT` ayari korunur.
  Yeni `guvenilirlik.ps1` + testleri; teslim akisi buna baglandi.
- **kota:** Acik (Codex'in yazdigi) rollout dosyalari paylasimli okunur, kilitli dosya taramayi dusurmez; suresi
  gecmis ikincil limit 0 sayilir.
- **konsolide:** Buyuk not yoksa bos dizi doner (tek ogeye donusme hatasi); `-boyutsiniri` CLI'dan gecer.
- **Komut onerisi:** Yanlis yazilan komutta (`kotta`, `konsolde`) en yakin komut onerilir; esik ad uzunluguna gore.
- **Onbellek anahtari** gun degisiminde yenilenir (Node ve PowerShell ayni bicim, parity testi).
- **compile:** Yakin-kopya kapisinda nadir sozcuk vetosu yalniz oran %5'i asinca; ayni kosuda yazilan notlar da
  korpusa girer. **Oturum durumu** dosyalari 14 gun tutulur, silme hatalari tek tek yutulur.

## 1.10.9 - 2026-12-10 - kill guard yanlis pozitifi, aktarim tasmasi, makbuz kaynagi, flush jeton olcumu

- **Kill guard kalan bes kacak bicim kapandi.** Metni uretip calistirma (`echo "claude -p x" | iex`,
  `$s="..."; iex $s`), dize birlestirme (`"cl"+"aude"`, `Stop-Process -Name ("no"+"de")`), degiskene alinan ad
  (`$n="no"+"de"; Stop-Process -Name $n`) ve filtre-sonra-Kill (`Get-Process | ? Name -eq node | % Kill`) artik
  engellenir. Birlestirme normallestirmesi `"..."+"..."` dizilerini tek dizeye indirir; yurutucuye boru/degisken
  varsa `claude -p` metnin her yerinde aranir. Zararsiz karsiliklari (`% CPU`, alakasiz ad, `echo "a"+"b" | iex`,
  `rg "claude -p"`) gecer. Regresyon: kill-guard 46/46, Node on filtre 9/9.
- **Yetim taramasi 8 KB esigini birakti (token denetimi #9).** Kisa ama anlamli oturumlar sessizce kayboluyordu;
  eleme flush'in kendi `<4 tur` kapisina (modelsiz, yerel) birakildi, yalniz <2 KB dosyalar atlanir.

- **Kill guard artik `claude -p` ARAYAN komutu engellemez (fail-closed).** Desen tum stdin JSON'una uygulaniyordu:
  `rg "foo|claude -p"`, aciklama alanindaki metin ya da Grep deseni engelleniyordu. Muafiyet YALNIZ `claude -p` /
  `codex exec` denetiminde: `pre-tool-use.ps1` arama/yazdirma komutuyla (grep, rg, findstr, Select-String, echo...)
  baslayan parcalarin metnini yalniz komut su unsurlardan HIC birini icermiyorsa denetimden cikarir: yorumlayici/yurutucu
  (iex, sh, bash, cmd, powershell, xargs, Start-Process...), `&`, `>`, parantez/`@(`/`{`, geri tirnak, `$(`, `--pre`,
  `--pager`, `-O`, `.\`, \r/U+0085/U+2028, ASCII disi tirnak, kacisli ya da dengesiz tirnak. Ad ile oldurme desenleri
  (taskkill, pkill, Stop-Process...) HER ZAMAN ham komutta calisir. Komutsuz araclarda (Task, MCP...) ham dize alanlari
  taranir; yalniz `pattern`, `query`, `glob` muaf. `kill-guard-on.mjs` on filtresi oldurme/ayar desenlerini ham yukte,
  alt ajan desenlerini cikarilan alanlarda arar.
  Ayni surumde kapanan acik bicimler: yorum icinde tirnak (`#`, `<#`), `path`/`file_path` tasiyan komutsuz araclarin
  alanlari, nesne/dizi `command`, sarmalayicilar (`sh -c`, `bash -lc`, `powershell -c`, `-EncodedCommand` cozulur, `iex`,
  `env`, `command`, `nohup`, `xargs`, `npx`), `claude --model x -p` / `-c -p` / `-pc` / `"-p"`, bolunmus adlar
  (`cla""ude`, `cl'au'de`, `@anthropic-ai/claude-code`), `codex <bayrak> exec` + onay sozcugu, oldurme bicimleri
  (`taskkill /FI IMAGENAME`, `Stop-Process -Id (Get-Process x).Id`, `.Kill()`, `GetProcessesByName`, CIM `Terminate`, joker adlar).
  Regex zaman asimi ve PowerShell korumasinin zaman asimi (on filtre desen yakaladiysa) FAIL-CLOSED engeller
  (`BEYIN_KILL_GUARD_ZAMAN_ASIMI_MS`, varsayilan 9000). Dosya araclarinda (Write/Edit) yazilan icerik alanlari taranmaz.
- **Aktarim tasmasi tek satir.** Hedefli aktarimlar PreToolUse'ta 900 karakteri asarsa her arac cagrisinda bir dilim daha
  damlamaz: tek `N aktarim bekliyor - tam metin: beyin aktar` satiri gelir, tum idler teslim edilmis isaretlenir
  (tekrar yok) ve makbuza `SAYI` / `tasan ids=` yazilir. Sigan kucuk kumeler eskisi gibi tam metinle gelir.
- **session-start makbuzu acilis kaynagini tasir.** Not artik `source=startup|resume|clear|compact` ile baslar
  (kaynak yoksa `yok`, taninmayan deger `bilinmiyor`); resume orani `beyin makbuz` kayitlarindan olculebilir.
- **flush cagrisi basina gercek jeton.** Ozetleyici `claude -p --output-format json` ile calisir; `usage`
  (girdi/cikti/onbellek oku-yaz) `flush` makbuzunun notuna ve engine.log'a yazilir. Ayni cagridir: ek model cagrisi yok.
  JSON ayristirilamazsa ham cikti kullanilir. Codex arka ucunda olcum yoktur.

---

## 1.10.8 - 2026-12-09 - gece telafisi, konsolidasyon ve gece geri getirme olcumu

- **Kacirilan gece zinciri telafi edilir.** 2026-12-09'da Windows Update makineyi 02:50-02:58
  arasinda yeniden baslatti, oturum 09:05'e kadar acilmadi; gorevler yalniz oturum aciksa
  kostugu icin (Interactive) derle/gom/bagla/topla/copcu/maliyet hic kosmadi ve
  StartWhenAvailable bunu telafi etmedi. Yeni `beyin-telafi` gorevi (oturum acilisi +5 dk ve
  kilit acilisi) `motor/scripts/telafi.ps1 -Uygula` kosar: derleme 26 saatten eskiyse zinciri
  bir kez, kilitli ve sirali kosar; gece zinciri 2 saat icinde zaten kosacaksa ya da bir gece
  gorevi su an kosuyorsa bekler. WakeToRun bilerek eklenmedi. Gorev ancak `beyin zamanla` ile kurulur.
  Yalniz BASARILI derleme taze sayilir (gorevin LastTaskResult'u 0 degilse ya da telafi icinde
  derle duserse `TELAFI_HATA`, exit 1, sonraki acilista yeniden dener). Kilit alindiktan sonra
  karar yeniden verilir; okunamayan kilit bayat sayilmaz, baskasinin kilidi icerigi yeniden
  dogrulanmadan silinmez. Adimlar arasinda gece gorevi baslarsa ya da gece zinciri
  yaklasirsa kalan adimlar birakilir. Elle: `beyin telafi` (kuru plan) / `beyin telafi -Uygula`.
- **Kavram konsolidasyonu (`motor/scripts/konsolide.ps1`, varsayilan KURU).** (a) cok sayida
  `## Guncelleme` bolumu tasiyan notlari tek model cagrisiyla govdeye katlar, (b) son
  `beyin denetle` raporundaki yakin ciftleri birlestirir (B'ye insan baglantisi varsa atlar),
  (c) 90 gun enjekte edilmemis/baglanti almamis notlari bahcivan olcumuyle arsive tasir.
  Gece tavani `-EnFazla 5` model cagrisi; orijinal her zaman once
  `90-archive/86-compiled/konsolide/<gun>/` altina kopyalanir, kopya alinamazsa not degismez.
  Cikti kapisi: baglanti kaybi, kalan `## Guncelleme`, %60'tan kisalma, frontmatter reddedilir.
  `## Ilgili notlar` modele gitmez, aynen geri eklenir. Hicbir sey silinmez.
  Model cagrisi oncesi A/B ozeti alinir; arsiv kopyasi, yazim, B'nin tasinmasi ve index.md
  temizligi tek `compiled.lock` altinda, ozet yeniden dogrulanarak yapilir (arada degisen not
  atlanir). Birlesmede A'daki `[[b]]`/`[[a]]` duz metne doner, A'nin Ilgili bolumundeki B satiri
  atilir; B'ye gelen baglanti sayiminda yol nitelikli `[[x/b]]` de sayilir. Emekli tasimasi
  yalniz `-Uygula`'da ve model islerinden sonra yapilir, makbuza sayilir. `beyin konsolide`.
- **`beyin ara` arsivi de tarar.** Arsivlenmis kavramlar enjekte edilmez ama `beyin ara` ve
  `beyin ara -Id <slug>` onlari bulur. On-goruntuler (`slug.<damga>.md`, status superseded) ve
  canli karsiligi olan slug'lar listelenmez; her slug bir kez.
- **Gece geri getirme olcumu.** `gom` gece basariyla bitince `gece-olc.ps1` dondurulmus holdout'u
  olcer; vektor rank-1 bir onceki olcumden 0,05'ten fazla duserse ya da kapi duserse
  `geri-getirme-gerileme.json` + engine.log uyarisi yazar ve doktor `geri getirme gerilemesi`
  satirini kirmizi gosterir. Diger gece isleri engellenmez (`BEYIN_GECE_OLC=0` kapatir).
  gom'un log/makbuzu olcumden ONCE yazilir; olcum 600 sn'de bitmezse PID ile sonlandirilir;
  olculemeyen gece onceki gerileme bayragini korur; exit 5 rapor yenilenmese de gerilemedir.
- **Dagitici:** `beyin konsolide` ve `beyin telafi` yollari eklendi.
- **Doktor `bakim zamanlamasi`** ipucu telafi yolunu gosterir.
## 1.10.7 - 2026-12-09 - aktarim teslimi, sessiz kayip ve baglam tasarrufu

- **Tek kanonik proje adi.** Acilis, `Get-BeyinProjectLeaf` kurallariyla (takma ad,
  worktree, jenerik -> `genel`, kisaltma) proje adini bir kez hesaplayip oturum
  durumuna (`proje`) yazar. Istem yolu (Node ve PowerShell) ve anlik teslim
  (kill-guard) hedefli aktarimi bu adla eslestirir; eskiden kill-guard cwd'nin
  herhangi bir yol parcasini sayiyordu (`-Hedef Documents` her oturuma dusuyordu).
- **Genel sayi kurali her yolda ayni.** Vault disinda hedefsiz aktarim tam metinle
  gelmez; acilista, istemde ve arac cagrisinda tek satir `genel | yeni N` gelir ve
  `SAYI` makbuzu yazilir. Vault icinde tam metin. Teslim deposu tektir
  (`handoff-teslim`); ayri `.genel` dosyasi kaldirildi. Vault ici testi ayiriciyla
  yapilir (`Beyin-yedek` artik vault sayilmaz).
- **Bayat aktarim TTL.** 7 gunden (devir 3 gun) eski acik aktarim enjekte edilmez;
  `beyin aktar` hepsini gostermeye devam eder. Bozuk aktarim JSON'u artik
  engine.log'a yazilir.
- **Sessiz teslim kaybi kapandi.** Maskeleme blogu dusururse (desen hatasi, bos
  cikti) alinan teslim isaretleri geri birakilir; aktarim sonraki yolda gelir
  (acilis, PowerShell istem yolu, Node istem yolu).
- **Fail-closed redaksiyon (kill-guard).** Ortak `gizli-desenler.json` okunamazsa
  anlik blok hic uretilmez; 9 kaba regex'e geri dusulmez.
- **Node istem kancasi kilidi.** Oturum kilidi alinamazsa durum kilitsiz yazilmaz;
  bayat kilit (olu PID ya da 30 sn) kaldirilir; makbuz `makbuz.lock` altinda yazilir.
- **SessionEnd teshisi.** Kanca, lib yuklenmeden once `session-end-giris.log`'a
  ve ardindan `session-end/GIRIS` makbuzuna giris yazar: "hic cagrilmadi" ile
  "yarida olduruldu" ayrilir. <8 KB transkriptlerin yetim taramasinda atlanmasi
  belgelendi (flush onlari zaten 'cok kisa' karantinasina alir).
- **Resume baglami.** `resume` acilisinda yalniz degisen bloklar (isletim satiri,
  niyet, uyarilar, aktarimlar) enjekte edilir; yetim taramasi yalniz
  startup/clear'da calisir. Hafif modda proje adi kanonik.
- **Flush on-filtre sinyalleri.** Esik KONMADI; flush makbuzuna
  `kul= yaz= tur= bayt=` sinyalleri yazilir. Model `FLUSH_BOŞ` derse de bos sayilir.
- **Vault CLAUDE.md 13,7 KB -> ~5,2 KB.** Yukleme sirasi ve motor komut
  paragraflari degistirilmeden `kurulum/KILAVUZ.md` sonuna tasindi; kurallar
  yerinde. `AGENTS.md` acilis tavani ve aktarim kurali ile esitlendi.
- **Boru hatti.** `kapasite` yasayan kanal/takim iscilerini dusurur; ProfileCarry
  Summary ya da 2 KB tavanli devir tasir; `bekci`/`doktor` durdurulmus kosu ve eski
  worktree'yi RAPORLAR (silmez); bakim gecikme uyarisi; kanca derlemesi yalniz 24 saat
  derleme yoksa; kavram sogumasi (`BEYIN_KAVRAM_SOGUMA_SAAT`, 6); compile top-K slug,
  araliklarla buyuk gun, indeks 300 tavan + arsiv; `bagla` ayni slug kumesinde
  yazmaz; `kullanim` Codex rollout'lari ve sentetik anahtar ayrimi; `copcu` derleme
  tmp artiklari; `flush` degismemis transkripti okumadan atlar; `session-end-giris.log`
  64 KB'ta doner.
- **Inceleme duzeltmeleri.** Node oturum kilidi EBUSY'de de bekler, alinamazsa
  PowerShell yoluna devreder (istem kaybolmaz); aktarim makbuzu/isaretleri durum
  yazimi + cikti basariliysa kesinlesir; tek makbuz kilit yardimcisi
  (`makbuz.node.lock`, bayat PID/yas temizligi); tum aktarim alanlari once maskelenir
  sonra kirpilir, desen hatasi engine.log'a yazilir; okunamayan `ts` bayat sayilir;
  klasor degisince kanonik proje yeniden hesaplanir; compact/resume kosu isaretcisi,
  takim ve aktarim bloklarini korur, yansima isareti yalniz basilinca silinir; geri
  alinan aktarimda damga ilerlemez; kurulu kill-guard native yardimciyi vault'tan
  yukler; ilk soguma kaydi `.state` yokken kaybolmaz.
## 1.10.6 - 2026-12-09 - hizli istem kancasi ve oturum durumu bakimi

- **Claude istem kancasi Node ile calisir** (`motor/hooks/prompt-counter.mjs`): kavram getirme (vektor + kelime), aktarim gosterimi ve sir redaksiyonu Node'a tasindi; istem basina ~0,6 sn (PowerShell ~2,7 sn). Onay satirlari (`onayla TASK-`, `baslat`, `birlestir`) ve takim iscileri PowerShell yolunda kalir. `kur.ps1` node varsa bu kaydi yazar; yoksa PowerShell launcher'i kullanir.
- Ollama'ya ulasilamadiginda kanca artik 10 sn fazladan acik kalmaz (yarim kalan baglanti sureci tutuyordu; 15 sn kanca sinirina dayaniyordu).
- `BEYIN_VAULT` susturma anahtari Node kancasinda da gecerlidir.
- 29 sir deseni tek kaynakta: `motor/hooks/gizli-desenler.json` (PowerShell ve Node ortak; dosya yoksa redaksiyon fail-closed).
- Oturum durumu bakimi: 24 saatten eski ve kimsenin tutmadigi `.lock`, 1 saatten eski `.tmp` dosyalari acilista (gunde bir) ve kapanista temizlenir; tutulan kilide dokunulmaz.
- Codex kanca baglami `BEYIN_CODEX_TAVAN` (4000-7000, varsayilan 6500) ile sinirlanir; sikistirma (compact) sonrasi acilis yalniz kisa bir toparlanma yonlendirmesi verir.
- `doktor` ve `kur.ps1` Node istem kancasini Beyin kancasi olarak tanir (yeniden kurulum ikinci girdi eklemez).

## 1.10.5 - 2026-12-07 - bellek ve oturum maliyeti

- Test calistiricisi varsayilan olarak PerFile calisir; Ollama modeli 30 dakika sonra bosalir.
- Ajan kapasitesi artik bos RAM ve commit headroom ile sinirlanir; kaynak olcumu en cok 2 dakika onbellekte kalir.
- Codex kanal zaman asimi `BEYIN_KANAL_TIMEOUT` ayarindan okunur. Prompt aktarim yigini bir kez goruldu sayilir ve acilis protokolu kisaltildi.

## 1.10.4 - 2026-12-07 - test kaniti ve pano denetimi

- **Motor test calistiricisi** `-Degisen` ile eslesen testleri secip gerekcesini yazar; tam Pester kapisi basariliysa surum ve test agaci kanitini kaydeder. `-AtlaKanitliysa` yalniz acikca istendiginde gecerli kaniti kullanir.
- **Pano** `tara` salt okunur eski lease ve etkinlik bulgularini raporlar; `assign` ve `resolve-handoff` sonrasinda gorunum/brifing yenilenir.
- **Worker-card kanit hatti** ve kopru hata tanisi iyilestirildi.
- **Merkez terminal arayüzü** işçi kimliklerini Türkçe rol/iş etiketleriyle
  gösterir, son olayları kısa yaş metnine çevirir ve eski aktarımlar için
  sıradaki adımı öne çıkarır. Tekrarlanan olaylar gruplanır; İşler sekmesinde
  pano kartları ile boş durum özeti görünür.

## 1.10.3 - 2026-12-07 - ozel icerik dislama ve hafizada arama

- **`<private>...</private>` bolumleri cikarilir** gunluk ozetleme, kaynak
  iceri alma, sohbet gecmisi ice aktarma ve ajan aktarim kaydindan once.
  Buyuk/kucuk harf ve satir duyarsizdir; ic ice etiketler desteklenir, acik
  kalan etiket mesajin sonuna kadar kapatir. Kod bloglari da kapsanir.
- **`beyin ara`** hafizada kavram, aktarim ve gunluk kayitlarini salt okunur
  arar; `-Id` ile tam kayit acilir. Komut kilavuza eklendi.
- **`beyin ara` ciktisi maskelenir ve guvenilmez olarak isaretlenir.** Tam not,
  aktarim JSON'u ve arama JSON bolumleri sir maskesinden gecer; JSON'da `uyari`
  alani bulunur ve maskeleme hatasi `[maskelenemedi]` olarak gorunur.
- **Pano okuyucusu sema v4/v5'i de kapsar; doktor AgentChef surumunu denetler.**
  `AgentChef surum uyumu` satiri 1.10.0 ve ustunu OK, daha eski/bilinmeyen
  surumu UYARI olarak raporlar; ag istegi yapmaz.

## 1.10.2 - 2026-12-07 - format sonrasi saglik turu

- **`kur.ps1 -KillGuard` kurulu Codex'e kill guard'i artik ekliyor.** Beyin
  Codex'te zaten kuruluysa kurulum eksik girdileri yalniz SAYIYOR, hic
  eklemiyordu: yeni bir makinede sonradan `-KillGuard` verilince surec oldurme
  ve onay kapisi korumasi yalniz Claude'a giriyor, cikti yine "4 girdi yerinde"
  diyordu. Artik eksik girdi eklenir; var olan girdilerin komut ve timeout'una
  dokunulmaz, yani onlarin guven hash'i bozulmaz. Yeni girdi icin Codex'te bir
  kez `/hooks` onayi gerekir.
- **Doktor sonuc kodlarindaki BASARISIZ'i yine yakaliyor.** 1.10.0'daki tam
  kelime eslesmesi `\b` ile yapiliyordu; `_` kelime karakteri sayildigi icin
  `GUNCELLE_KUR_BASARISIZ` gibi kodlar `motor logu` satirinda gorunmuyordu.
  Artik harf siniri kullaniliyor.
- **Acilis saglik uyarisi kota mesajini doktorla ayni desenle eliyor.**
  `session-start` "hit your limit" (aradaki kelime olmadan) satirini motor
  hatasi sayiyordu; doktor saymiyordu. Desen tek.
- **Codex durum raporu triyaji buyuk harfli Turkce istegi kacirmiyor.**
  `(?i)` eslesmesi tr-TR kulturunde `BEKLIYOR`/`BEKLİYOR` gibi buyuk I iceren
  istek kelimelerini gormuyor ve mesaj "bilgi raporu" diye erken kapanabiliyordu.
  Kultur-bagimsiz `Test-BeyinMatch`'e alindi.

## 1.10.1 - 2026-11-30 - onay satiri Turkce I hatasi

- **Buyuk I iceren kart kimlikleri onay satirindan dusmuyor.** Onay komutlari
  (`onayla TASK-x`, `baslat <runId>`) tr-TR kulturuyle buyuk/kucuk harf
  duyarsiz araniyordu: `I` -> `ı` oldugu icin `[A-Za-z]` eslesmiyor ve buyuk I
  iceren kimlikler sessizce kayboluyordu (olculdu: 22 satirdan 6). Eslesme artik
  kultur-bagimsiz; tr-TR regresyon testi eklendi.

## 1.10.0 - 2026-11-30 - kanca hizi, aktarim yigini, merkez

- **Oturum acilisi hizlandi.** `session-start` ata surec zincirini tek CIM
  sorgusuyla okuyor (4-7 sn -> ~0,9 sn); alt-ajan rollout'larini eleme sonucu
  onbellege alinir.
- **Aktarim yigini temizleniyor.** `aktar -Tur bilgi` geldi; `--help` gibi
  yardim cagrilari mesaj diye kaydedilmez; soru tasimayan Codex durum raporlari
  triyajla kapanir ve gece `topla-uygula` bu triyaji da uygular.
- **Kota mesajlari motor arizasi sayilmaz.** "You've hit your 5-hour limit"
  gibi rakam/tire iceren mesajlar da kota olarak taninir; doktor `motor logu`
  satirinda tam kelime eslesir (kavram notu adindaki "basarisizligi" artik
  kirmizi yakmaz).
- **Gece vektor isleri** Ollama kapaliysa once onu kaldirir.
- **`beyin merkez`**: dikkat isteyenler ustte, onay tavani, dar ekranda cubuk
  onceligi, DIKKAT rozeti ve kisaltma sozlugu.

## 1.9.9 - 2026-11-26 - aktar dinle sure tasmasi

- **`beyin aktar dinle` sure verilmeden cokmuyor.** `-Sure` verilmeyince (ya da
  `0`) bitis zamani `[datetime]::MaxValue` oluyordu; kalan bekleme suresi
  `[Math]::Min(int, double)` ile hesaplanirken PowerShell int asiri yuklemesini
  secip `MethodException` firlatiyordu ve dinleyici ilk turda dusuyordu. Hesap
  artik double'da kirpilip sonra int'e cevriliyor.

## 1.9.8 - 2026-11-26 - PID yeniden kullanimi

- **Bitmis isci artik "canli" gorunmez.** Windows kapanan sureclerin PID'lerini
  yeniden dagitir. `beyin bekci`, `beyin merkez` ve kosu panosu bir isciyi ya da
  gozetmeni yalniz kayittaki PID ile bir surec yasiyor diye canli sayiyordu:
  2026-11-10 kosusunun isci PID'i 2026-11-25'te `esbuild`'e verilmisti ve bekci
  onu "canli isci" diye gosterdi - o PID'i kapatmak baska bir programi oldururdu.
  Artik surec, kaydin baslangicindan (`startedAt`, gozetmende `createdAt`) 10
  dakikadan daha gec baslamissa o isci sayilmaz. Baslangic okunamazsa eski
  davranis surer; bu kontrol oldurme kararina tek basina dayanak degildir.

## 1.9.7 - 2026-11-10 - Yedek budamasi

- **brain-cli yedekleri artik sinirsiz birikmez.** `beyin yedek` brain-cli ile
  alindiginda `.brain/backups/backup-*` klasorleri hic budanmiyordu (13 kopya,
  ~600 MB, 100 binden fazla dosya; her biri `.git` ve `.state` dahil). Artik
  basarili bir brain-cli yedeginden sonra ayni `-Tut` siniri (varsayilan 5,
  `0` = budama yok) uygulanir: yalniz `manifest.json` tasiyan tam yedekler
  sayilir ve en yenileri tutulur. `manifest.json`'siz (yarim) klasorlere
  dokunulmaz, yalniz yolu bildirilir. **Ilk gece kosusu eski brain-cli
  yedeklerinden 5'ten fazlasini siler.**
- **Sef MCP testi gercek depoyu kirletmiyor.** `server.test.mjs` sunucuyu calisma
  klasoru koku ile kuruyordu; `motor\` altindan kosunca satir ici brif
  `motor\motor\scripts\.state\...` altina yaziliyordu. Test artik gecici kok kullanir.

## 1.9.6 - 2026-11-10 - Gece yedegi geri dusus

- **`beyin yedek` brain-cli basarisiz olunca artik yedeksiz kalmaz.** brain-cli
  kuruluysa yedek onunla alinir; ama o arac `.state` klasorlerini haric
  tutmuyor ve kopyalama sirasinda silinen bir oturum dosyasinda
  (`motor/hooks/.state/sessions/*.json`) kod=1 ile duser. 8 Kasim gece yedegi
  boyle dustu ve o hafta hic yedek yoktu (`beyin doktor`: zamanlanmis gorevler
  CALISMIYOR). Artik sifir olmayan kodda motorun kendi yedegine (`yedek.ps1`:
  `.state` haric, `TAMAM.txt` isaretli) dusulur; cikis kodu onunki olur.

## 1.9.5 - 2026-11-10 - Merkez bellek duzeltmesi

- **Uzun acik kalan `beyin merkez` artik bellegi biriktirmez.** Panel 10
  dakikalik tam bellek toplamasini yalniz "ekranda hareket yokken" yapiyordu;
  surekli calisan bir ajan oldugu surece (cok oturumlu makinede hep) hic
  yapmiyordu. Canli olcum: 3,4 saat acik kalan panel 3,3 GB ozel bellege
  cikmisti. Toplama artik hareketten bagimsiz 10 dakikada bir calisir.
- **Emniyet supabi `BEYIN_MERKEZ_BELLEK_MB`** (varsayilan `1536`): toplamadan
  sonra bile ozel bellek bu degeri asarsa panel, kosan ya da siradaki bir is
  yokken, secili sekmesini koruyarak kendini yeniden yukler (yalniz
  baslatici altinda; `0` kapatir). `engine.log`'a bir satir duser.

## 1.9.4 - 2026-11-08 - Merkez Claude kota karti

- `beyin merkez` Genel sekmesine **KOTA** karti: Claude abonelik kotasinin 5 saatlik oturum
  ve 7 gunluk pencere yuzdesi, sifirlanmaya kalan sure. %70 sari, %90 kirmizi; %90 ustunde
  teshis satirina da duser. Dar ekranda ozet satirinda `kota %N`.
- Veri Claude Code'un kendi girisiyle 2 dakikada bir okunur (birden cok merkez penceresi
  `.state\kota.json` uzerinden tek cagri paylasir; hata sonrasi 10 dk bekler, zaman asimi 4 sn).
  Jeton diske, loga ya da ekrana yazilmaz; onbellek yalniz yuzde + sifirlama zamani tutar.
  Uc belgelenmemistir: duserse ya da giris suresi dolarsa kart son olcumu "eski olcum" diye gosterir.
- Yeni ayar `BEYIN_MERKEZ_KOTA` (`acik` | `kapali`; kapali: ag cagrisi yok). `r` kotayi da tazeler.

## 1.9.3 - 2026-11-07 - Merkez bakim turu (B)

- `beyin merkez` icinde `B`: bekleyen guvenli bakimi tek onayla sirayla kosar. Acik aktarim varsa
  `aktar -Topla -Uygula`, deneme tavanina carpan gun varsa `derle-zorla`, bugunku maliyet 6+ saat
  eskiyse `maliyet`. Yalniz beyaz listede 'serbest' komutlar; birden cok adimda liste gosterilip `Y` istenir.
- Yardim (`?`) ve KILAVUZ tus tablosuna `B` eklendi.

## 1.9.2 - 2026-11-07 - Merkez takilan derlemeyi tek tusla cozer

- `beyin merkez` teshis satiri artik deneme tavanina carpmis gunleri gosterir
  ("N gun derlenemiyor (deneme tavani)"); `d` ya da tiklama `beyin derle-zorla`
  calistirir (beyaz listede serbest; butceden 1 cagri). Eskiden bunu yalniz
  `beyin doktor` soyluyordu ve elle `compile.ps1 -Force` gerekiyordu.
- `?` komut paletine `derle-zorla` eklendi.

## 1.9.1 - 2026-11-07 - Derleyici gunleri bosuna kaybetmiyor

Hata duzeltme. Gece derleyicisi bir gunu 3 denemede tavana carpinca o gun bir
daha derlenmiyordu; iki altyapi durumu yanlislikla deneme sayiliyordu:

- **Ag/kota/giris hatasi artik deneme sayilmaz.** Olculdu: 2026-11-07 04:09 DNS
  kesintisi (ENOTFOUND) modeli hic calistirmadan gune deneme yazdi.
- **Derleyici kancanin surec agacindan kopuk baslar.** Kanca zaman asiminda ajan
  tum agaci olduruyordu; olculdu: session-start'in baslattigi 15 derleyicinin 5'i
  sonuc yazmadan oldu. Uc kanca (session-start, session-end, pre-compact) artik
  derleyiciyi Win32_Process.Create ile baslatir; olmazsa eski yola duser.
- Deneme model DONDUKTEN sonra sayilir. Surec model cagrisinda olurse geride
  `compile-deneme-askida.txt` kalir ve bir sonraki kosu o denemeyi sayar: her
  seferinde coken "zehirli gun" korumasi aynen surer.
- Tavana carpmis gun varsa: `compile.ps1 -Force` (doktor bunu soyler).

## 1.9.0 - 2026-11-06 - Merkez etkilesimli ve tiklanabilir, aktarim topla

`beyin merkez` artik yalniz izlemiyor; bekleyen isi oradan bitirirsin.

### Fare, komut paleti ve aktarim toplama (2026-11-06)

- **Merkez tiklanabilir:** sekmeye tikla; satira tikla = sec, tekrar ya da cift
  tikla = Enter; sag tik = satirin eylemleri; teker kaydirir; alt cubuktaki tus
  ipucuna tiklamak o tusa basmakla ayni. Iki sutunlu Genel ekraninda tiklanan
  sutun dogru secilir. Onay penceresi fareyle onaylanmaz; klavyeyle `Y` ya da
  kod. Shift + surukle metin secer. Kapatmak: `beyin ayar BEYIN_MERKEZ_FARE kapali`.
- **Komut paleti (`?`):** gunluk komutlar ne ise yaradiklariyla listelenir ve
  tik ya da Enter ile yeni sekmede calisir (yalniz gosteren komutlar + aktarim
  toplama).
- **`beyin aktar -Topla [-Uygula]`:** acik aktarimlari tek tek `-Tamam` yazmadan
  kurallarla toplar: isci/gecici klasor devri (hic teslim edilemiyordu), yerine
  yenisi gelmis devir, 7 gunden eski devir, teslim edilmis yanit, teslim edilip
  3 gundur kapatilmamis soru, 14 gundur teslim edilemeyen soru. Taze ya da
  henuz gorulmemis mesaj KALIR; kayitlar silinmez (kapatan ve neden yazilir).
  Varsayilan kuru. Merkezde `T` (aktarim satiri), teshiste `d`; oto-duzelt
  aciksa kendiliginden.
- **Kok neden duzeltmesi:** takim iscisi worktree'si (`TASK-*`, `_integration`)
  ve gecici klasor oturumlari artik devir yazmiyor - o klasorde yeni oturum
  acilmadigi icin hic teslim edilmiyor ve birikiyordu (olculen: 78 acik
  aktarimin 26'si). Yanitlar gosterildigi anda kapanir (eskiden `-Bekle`
  kullanilmadiysa sonsuza dek acik kaliyordu).
- Duzeltme: dar pencerede (120 sutun alti) secili satir gorunur alana
  kaydirilmiyordu (etkin sekme cipi secim saniliyordu); kaydirma olunca ikinci
  satirdaki sekme cipleri kayboluyordu.

- **Yeni sekme `5 Isler`** (gelen kutusu): onay bekleyen kartlar ve kosu kapilari,
  kosularin siradaki adimi, teshis (neden, etki, duzeltme), acik aktarimlar ve
  merkezden calisan son islemler tek ekranda.
- **Eylem tuslari** secili ya da isaretli satira uygulanir: `o` onayla (kart:
  insan onayi + `done`, dogrulayan olarak sen: `--verified-by user`; kosu:
  `baslat`/`birlestir` onayi + start/merge), `O` kosunun incelemedeki butun
  kartlari, `n` siradaki adim (topla, butunlestir, dogrula, sef incelemesi,
  surdur), `x` durdur ya da yetim karti iptal, `d` teshisi duzelt, `t`
  aktarimi kapat, `e` satirin butun eylemleri. `Bosluk` isaretler, `*` ayni
  turden hepsini isaretler, `u` temizler.
- **Insan onayi merkezde:** onay gerektiren her eylem once bir pencerede
  listelenir; `Y` ile (ya da `BEYIN_MERKEZ_ONAY kod` ise ekrandaki 4 haneli
  kodla) onaylarsin. Tek pencerede birden fazla onay varsa kod her zaman
  istenir; butun onay kimlikleri pencerede listelenir. Onay kaydinin kanali `merkez`, ajani `insan`. Etkilesimsiz
  pencerede (ajan kabugu, `-Tek`) eylem yoktur. `BEYIN_MERKEZ_ONAY kapali`
  merkezden onayi kapatir; sohbet satirlari (`onayla`, `baslat`,
  `birlestir`) eskisi gibi gecerlidir.
- **Komutlar sirayla calisir:** kisa adimlar gizli, uzun takim adimlari yeni
  Windows Terminal sekmesinde; sonuc `SON ISLEMLER`de ve mesaj seridinde.
  Bir adim basarisiz olursa sirada kalanlar durur. Yalniz beyaz listedeki
  `beyin` komutlari calisir; ajan metninden serbest komut calismaz.
- **Teshis yeniden yazildi:** her teshis neden, etki ve tek tusluk duzeltme
  tasir. Yeni teshis: "kosu N dk'dir sefi bekliyor" (isciler bitti, siradaki
  adim senin). Yetim kartlarin hepsi tek eylemde iptal edilir (teyitli).
- **Oto-duzelt (`z`, ayar `BEYIN_MERKEZ_OTO`):** yalniz guvenli adimlar
  kendiliginden calisir (maliyet taramasi, biten iscilerin sonucunu toplama),
  anahtar basina 30 dk'da bir. Onay, durdurma, birlestirme ve dogrulama asla
  oto degil.
- Duzeltme: `c` (kopyala) `TASK-DOC2-ZIMMET` gibi harfli kart kimliklerinde
  calismiyordu (beyaz liste yalniz `TASK-<sayi>` kabul ediyordu).
- **Genel'de gorunur:** bekleyen insan isi varsa ust seritte "N is seni
  bekliyor" ve tuslar; onay satirlari Genel'de de `o` ile onaylanir.
- **Sinif tablosu:** her calistirilabilir komut tek sinifa bagli: serbest
  (oto olabilir), adim (kosuyu ilerletir, oto olmaz), onay, tehlike (her zaman
  kod). Onay penceresi her adimin etkisini yazar (kalici, geri alinamaz).
- **Yurutme aninda yeniden denetim:** onay yazilmadan hemen once kart hala
  incelemede mi, kosu hala ayni kapida mi taze okunur; degistiyse o kart
  atlanir ("atlandi: durum degisti"). Pano okunamazsa onay yazilmaz.
- **Onay penceresi 60 sn** icinde onaylanmazsa reddedilmis sayilir; her ret
  makbuza kodla duser (`EYLEM_RED`: beyaz-liste-disi, insan-teyidi-yok,
  durum-degisti, iptal-edildi, zaman-asimi).
- **TAKILI bolumu:** hata seviyesindeki teshisler Isler'de onaylarin hemen
  altinda.
- **Oto-duzelt geri cekilir:** basarisiz oto adim 1-2-4 dk bekler, 3 hatada
  vazgecer ve "elle bak" satiri cikar; ayni anda tek oto isi.
- **`S` sessiz mod:** 30 dk -> oturum -> kapali; yalniz ses ve Windows
  bildirimi susar, onaylar ve sayaclar gorunur kalir.

### Bekci 2.0 ve doktor ozeti

- **`beyin bekci` artik karar veriyor.** Oturum dosyalari yerine CANLI ajan
  surecleri listelenir; her biri icin bellek (surec agaci toplami), sessizlik,
  son yaptigi is ve gerekceli karar:
  - **GUVENLE KAPATILABILIR:** turu bitmis, esik (120 dk) ustu sessiz, panoda
    acik karti yok.
  - **BAK:** acik kart sahibi, uzun suredir ayni aracta (izin bekliyor
    olabilir), esik alti ya da son durumu okunamadi.
  - **DOKUNMA:** son 10 dk etkin, is suruyor ya da calisan takim iscisi.
  Kapatirsan bosalacak bellek ve bellegi kimin tuttugu (ajan oturumlari,
  sahipsiz node, diger uygulamalar) yazilir. Panoya YALNIZ guvenle
  kapatilabilirlerin komutu gider. `-Hepsi` dokunma grubunu da acar.
- Duzeltme: kapanmis oturum kayitlari ve bitmis kosularin olu iscileri artik
  satir satir listelenmez; olu isciye `takim durdur` onerilmez.
- Merkez bellek teshisi bekcinin son kararini gosterir ("6 oturum guvenle
  kapatilabilir, ~5,6 GB"); `d` bekci raporunu acar.
- **`beyin doktor` ozeti:** sorunlar en ustte, oncelik sirasiyla (GUVENLIK,
  VERI KAYBI, CALISMIYOR, KAYNAK, BAKIM), her biri tek adimlik duzeltmesiyle.
- Duzeltme: sir taramasi dosya yolundaki Windows kullanici adini "maskelenmemis
  sir, rotasyona al" diye bildiriyordu; yol konusu `mutlak yol` kontrolunde
  kalir, sir taramasi yalniz gercek sir kategorilerini sayar.

## 1.8.1 - 2026-10-29 - Saglik turu: butun komutlar denetlendi

35 komutun tamami tek tek calistirildi ve olculdu; bulunan her sorun duzeltildi.

- `beyin durum` ve `beyin doktor` baska bir doktor calisirken artik hemen
  "ZATEN CALISIYOR (kod 3)" deyip cikmaz; 30 saniyeye kadar bekler, ilki bitince
  sonucu verir. Sure `-BeklemeSiniri <sn>` ile degisir; dolarsa yine kod 3.
- Yardim ekrani her komutu gosterir: `beyin codex`, `beyin claude`,
  `maliyet-tara` eksikti. Bir test, dagiticidaki her komutun yardimda yer
  aldigini artik her kosuda denetler. KILAVUZ'a `beyin codex` ve `beyin claude`
  bolumleri eklendi.
- `beyin copcu` 236 sn'den yaklasik 60 sn'ye, `beyin denetle` 120 sn'den
  yaklasik 39 sn'ye indi. Aday listesi ve rapor icerigi birebir ayni; silme
  kapilarinin hicbiri gevsemedi.
- `beyin codex liste` / `beyin claude liste` varsayilan olarak acik ve son 24
  saatte kapanmis isci kayitlarini gosterir (`-SonSaat`, tumu icin `-Hepsi`).
  Eski kayitlar silinmez; `durum <id>` ile okunur. merkez Ajanlar sekmesi ayni
  kurali kullanir, eski `turn-error` satirlari ve yinelenen satirlar gitti.
- `beyin aktar -Bayat <gun>`: gun esigini asan ya da hedef klasoru artik
  bulunmayan acik aktarimlari gerekceleriyle listeler; `-Uygula` kapatir.
- Duzeltme: `beyin aktar -Tamam` kanal bildirimlerinde her zaman
  "aktarim kapatilamadi" veriyordu (kayitta `doneBy`/`doneTs` alani yoktu).
- Duzeltme: kanal, yuk altinda yeni Codex'in surum yoklamasi 5 sn'de
  bitmeyince sessizce eski bir Codex kopyasina (or. 0.147.0) dusuyordu ve
  model gpt-6 ailesinden gpt-5.6'ya iniyordu. Yoklama 15 sn ve bir tekrar alir;
  dogrulanamayan bir aday varken otomatik secim acik hatayla durur.
- Duzeltme: ayni projede `beyin codex ac` ile acilan iki isci ayni gorev
  anahtarini paylastigi icin ikinci iscinin isi "Task already claimed"
  hatasiyla reddediliyordu. `ac` ciktisi artik JSON'dan once uyari satiri basmaz.
- Duzeltme: paralel yazmada gunluk satiri kaybolabiliyordu (6 surec x 50 satirda
  293/300). Dosya acikken artik tek yazici var; 10 ardisik kosuda 300/300.
- Duzeltme: "keys" sozcugu kelime cikariminda Hashtable.Keys ozelligiyle
  cakisiyor ve `True` olarak sayiliyordu.
- Duzeltme: kanal testleri tamamlandi bildirimlerini gecici test vault'u yerine
  gercek vault'un aktarim kutusuna yaziyordu.
- Duzeltme: kanal baglantisi tur sirasinda kopup ayni tur sonradan tamamlaninca
  kayit "failed" kaliyor ve iscinin cevabi kayboluyordu. Artik dogrulanmis gec
  tamamlanma kayda ve cevaba islenir; once "failed" bildirimi gittiyse bir kez
  "completed" bildirimiyle duzeltilir. Yeni kayitlar kapanis kaynagini, cikis
  kodunu ve PID'i tasir.
- Betik kodlamasi: butun betikler UTF-8 BOM + CRLF.

## 1.8.0 - 2026-10-28 - Durust kanal durumu, canli gorunum ve tutarlilik denetimi

- `beyin codex` durumu turun gercek sonucundan gelir: arada toparlanan arac
  hatalari `Warnings` alanina yazilir, tamamlanmis tur artik "failed" diye
  bildirilmez.
- Model secimi once Codex'in kendi `model/list` cevabindan yapilir; secim kayda
  yazilir. Abonelik hesabinda butce freni limit yuzdesine bakar, uydurma API
  maliyeti gostermez.
- Bilinmeyen motor degerleri varsayilana cevrilmez; sinyalle kapanan isci
  "interrupted" olarak ayrilir. Isci sureci olurse kayittaki thread ile devam
  edilir (plan, not ve checkpoint dosyalari).
- Coklu Codex profili (`CODEX_HOME`) secimi ve limitte profil gecisi
  (varsayilan kapali).
- `beyin merkez`: kanal ve takim iscileri tek tabloda (rol, proje, durum, son
  olay, bekleyen onay, sure, etkin jeton).
- Aktarim bildirimleri tekillesir; makbuz zinciri kaydedildi -> gosterildi ->
  okundu. Aktarimlar A2A durumlarini tasir (submitted, working, input-required,
  completed, failed, canceled); eski kayitlar okunur.
- `beyin gecmis` ve proje ici tek rapor koku; kanal ve sef MCP gecisleri ortak
  gecmise yazilir.
- Transcript okumalari yalniz kullanici ve asistan duz metnini alir.
- Ipucu-komut tutarlilik denetimi: belgelerdeki ve ipuclarindaki her `beyin`
  komutu ve takim bayragi gercek CLI'ya karsi denetlenir.
- `beyin bekci` yetim ve asiri `node_repl` sureclerini raporlar.
- Geri getirmede RRF birlesimi eklendi ama varsayilan KAPALI (isabeti
  artirmadan gecikmeyi iki katina cikariyordu); `beyin ayar BEYIN_GETIRME_RRF 1`
  ile acilir.
- Codex'ten Claude'a geri kanal: `beyin aktar` + `beyin aktar dinle` (ADR-013 eki).

## 1.7.0 - 2026-10-27 - Canli isci kanallari ve AgentChef 1.9.0 uyumu

- `beyin codex`: kalici app-server kanali, ayni thread'de cok tur, steer,
  interrupt, teslim/handoff dogrulamasi ve exec/resume yedek yolu. TUI
  paylasimi yalniz sahipli loopback sunucusuyla yapilir.
- `beyin claude`: kalici stream-json Claude kanali; sahipli ac/sor/kapat
  akisi ve oturum baglaminin korunmasi. Sef MCP sunucusu ortak isci
  araclarini sunar; MCP kaydi kullanicinin/sefin ayri adimidir.
- Kill guard sahip-işçi istisnasi: yalniz kayitli sahip kendi isci job'unu
  kapatabilir; diger ajanlar ve PID kimligi degisen surecler korunur.
- Codex ikilisi tek noktada cozulur: BEYIN_CODEX_YOLU onceligi, yoksa
  kurulum adaylarindan en yeni surum. Exec/app-server/sema/TUI ayni ikiliyi
  kullanir; yol, surum ve cakisan kurulumlar kayda girer.
- Gecici sandbox setup-refresh hatasinda 10-40 sn araliklarla en fazla uc
  deneme, yalniz son denemede unelevated geri dususu. Ortak baslangic
  kilidi ilk komut/ajan olayina veya 60 sn'ye kadar ACL yarisini sinirlar.
  Gecerli cevap stderr uyarisi yuzunden basarisiz sayilmaz.
- Isci butcesi etkin jetonla hesaplanir: (input-cached)+output+cached*0.1.
  Varsayilan 2.000.000; -JetonButce / BEYIN_CODEX_JETON_BUTCE ile degisir.
- Windows PowerShell 5.1'de ebeveyn UTF-8 kodlamasinin stdin'e BOM
  eklemesi duzeltildi. Gecerli canli tur, eski rollout hash farki nedeniyle
  yeniden gonderilmez; normal cevap metni setup retry'i tetiklemez.
- AgentChef 1.9.0: yazan isci kosusunda integrate sonrasi lead-review
  gosterilir; verify/merge gecen inceleme ister. cleanup --approved,
  merge'de worktree silme --cleanup-approved ile kullanicinin ayri
  onayina baglidir. AgentChef 1.8.x icin eski ipuclari korunur.
- Close-BeyinHandoff basarili kapanista aktarim gorunumunu yeniler;
  kapanmis aktarimlar ekranda acik kalmaz.

Onceki yayinlanmamis Merkez duzeltmeleri de bu surume dahildir:

- Salt-okunur takim kosulari `collected` kalir (integrate/merge yok); sahip kartlari done/cancelled yapsa da kanatta
  isciler sonsuza dek "incelemede" gorunuyordu (bir projede: 12 kapali kart, 12 aktif isci). Artik kart son durumu kazanir:
  done -> bitti, cancelled -> kapali, blocked -> engelli; butun iscilerinin karti kapanmis kosu bitmis sayilir ve aktif
  gorunumden duser.
- Salt okunur kosu bitisi: AgentChef 1.8.4+ `completed` durumu (completion.partial ile "yarim kaldi")
  ve eski motorda `collected` + butun isciler collected + (yazma kapsami bos ya da kartlar kapali) -> "✓ RAPORLAR ALINDI";
  artik "ŞEF SIRASI · bütünleştir" gostermez. Sure son iscinin bitisinde durur (yeniden toplama 3 dk'lik kosuyu "12 sa" yapiyordu).
- Guvenlik sertlestirmesi (2026-10-22 denetimi, dusuk): Windows bildirimi metni `Get-CizToastMetni` ile XML 1.0'da gecersiz
  kontrol karakterlerinden temizlenir, sinirlanir ve kacirilir; boyle bir karakter `LoadXml`'i dusurup bildirimi sessizce
  kaybediyordu.

## 1.6.3 - 2026-10-19 - Insan onayi: harfli kart kimligi

- `onayla TASK-x` sohbet satiri yalniz TASK-<sayi> taniyordu: `onayla TASK-VP-TR2` hicbir sey yazmadan DUSUYORDU
  (terminaldeki `beyin pano onayla` da reddediyordu). Kart kimligi artik TASK-<harf/rakam/tire>. Tek ayristirici
  (Get-BeyinOnayKomutlari) onayla/baslat/birlestir satirlarini okur: bas/son bosluk, sondaki . ! ve satiri saran tirnak
  hosgorulur; fiil ve kimlik TAM eslesir ("onaylamam TASK-1", "onayla TASK-1 ve ..." onay degildir); onay yine
  yalniz kullanicinin kendi mesajindan. Merkez kopyalama beyaz listesi ayni kimligi kabul eder.

## 1.6.2 - 2026-10-19 - Merkez: takim kosusu kapasitesi; Turkce takim ciktisi

- 3. sekmede kosu satirinin altinda kapasite satiri (AgentChef 1.8.2+ kaydi): "önerilen 0 · sahip onayı 1" (sahip
  asimi, sari) ve "başlangıçta 2→1 (neden)" (baslangicta dusurme). Eski kayitta satir cikmaz.
- `beyin takim`: AgentChef ciktisi UTF-8 yakalanir; Turkce Windows konsolunda (OEM 857) 'çğüş' artik '├ğ─ş' olmaz
  (yalniz ekran; kayit dosyalari zaten UTF-8). AgentChef 1.8.2 ile birlikte calisir.

## 1.6.1 - 2026-10-19 - Merkez: Claude isleri gorunur, canli kapasite, canli korelasyon

- **Claude Code Workflow / Agent iscileri merkezde (3. sekme):** takim kosusu kaydi birakmayan Workflow kosulari ve
  Agent araciyla acilan alt ajanlar `~/.claude/projects/<proje>/<oturum>/subagents` altindan salt okunur izlenir
  (journal olaylari + meta; transkript icerigi okunmaz). Satirda proje, tur, durum, biten/toplam, hata, acik ajan,
  faz, yas. Genel sekmesinde calisan Claude isi varken artik "calisan kosu yok" yazmaz; sekme cipi ikisini sayar.
- **`beyin kapasite [-Json]`:** canli es zamanli ajan onerisi tek formulden (commit esigi asildiysa 0-1; aksi halde
  (bos RAM - 2 GB) / 1,5 GB, tavan 8). Eski formul commit %88'de bile 4 oneriyordu. Her kaynak olcumu
  `.state\kapasite.json` (v1) yazar; AgentChef takim kosusu isci sayisini oradan alir.
- **Canli korelasyon:** teshis satiri onerilen komutun bugunku son calismasini gosterir ("son calistirma 2 dk once",
  makbuzdan); eski aktarim teshisinde `c` dogrudan `beyin aktar -Tamam <id>` kopyalar. Kaynak olcumu en cok 1 dk eski
  (eskiden 10 dk'lik dosya onbellegi: bekci %96 olcerken panel eski degeri gosterebiliyordu).
- **`beyin aktar dinle -Kime claude [-Proje x]`:** canli uyandirma. Claude Code Monitor araciyla baslatilir; yeni aktarim
  gelince tek satir basar (tam metin yok) ve bosta oturum uyanir (olculdu: aktarim yazildiktan hemen sonra olay).
  Eskiden `beyin aktar dinle` "dinle" metinli bir aktarim GONDERIRDI; dagitici artik dinleyiciye yonlendirir.
- **`r yenile`:** alt cubukta her zaman; kaynagi yeniden olcer, maliyet/bugun/aktarim/Claude isci onbelleklerini atar.
- KILAVUZ: takim kosusu isci sayisi sabit 1-4 degil; `aktar` kalici kayittir ve anlik degildir, bosta Claude oturumunu
  uyandiran kanal Claude Code oturumlar arasi mesajidir (SendMessage).

## 1.6.0 - Merkez: istege bagli ses, yardim katmani, filtre, sertlestirilmis guvenlik

Merkez ekrani hala **salt okunurdur**: `onayla` / `baslat` / `birlestir` satirlarini sohbete yine sen yazarsin;
`c` yalniz beyaz listedeki bir komutu panoya koyar, satir sonu eklemez.

- **Istege bagli ses (varsayilan kapali):** iki yeni ayar, `beyin ayar` ile degisir.
  - `BEYIN_MERKEZ_SES`: `kapali` (varsayilan) | `ton` | `toast`. `ton`: konsol bipi; hata inen (880/587 Hz), onay
    bekliyor cikan (659/988 Hz), kosu bitti uclu arpej, uyariyla biten kosu tek yumusak nota; iptal edilen ya da
    sahipsiz kosu sessiz. `toast`: Windows bildirimi kendi sesiyle gelir; ayar `toast` degilken bildirimler sessizdir
    (eskiden Windows'un varsayilan sesi her bildirimde caliyordu).
  - `BEYIN_MERKEZ_SESSIZ`: `SS-SS` ya da `yok` (varsayilan). `23-08` gece yarisini asar; ortam degiskeninden elle
    gelen `8-17` de kabul edilir. Gecersiz deger yok sayilir ve `?` yardiminda "gecersiz" diye gosterilir.
  - Ayni olay bir kez calar (hata > onay > uyari > kosu bitti, en agir olanin tonu). Esikte gidip gelen alarm
    (ornegin bellek commit %84/%85) 30 dk susar. Ilk cizimde var olan durumlar calmaz; yalniz sonradan olusanlar.
  - Ayarlar panel acilirken okunur: degistirince paneli kapatip yeniden ac. Kosu panosunun (`takim-izle`) toast'lari
    ayni iki ayara uyar (kosu panosu yalniz toast sesi verir, konsol bipi vermez).
- **`?` yardim katmani:** tuslar, renk ve simgeler, ses durumu (etkin kip ve sessiz saat) tek ekranda; `Esc` ya da
  `?` kapatir. Alt cubukta `? yardim` her zaman durur, dar pencerede de.
- **`f` filtre:** Genel ve Ajanlar sekmesinde hepsi -> sorunlu -> Claude -> Codex. "Sorunlu": engelli, incelemede,
  duraklatilmis, bayat ya da uzun aracta takili ajan. Alt cubuk etkin filtreyi yazar.
- **`g` ilk soruna atla:** ilk teshis satirina ya da engelli/incelemedeki ajana gider (gerekirse Genel sekmesine
  gecer); sorun yoksa "sorun yok" der.
- **BUGUN seridi:** saatlik seri artik kayan son 24 saat (dunun kalan saatleri + bugun); etiket gercek hucre sayisini
  yazar (170+ sutunda 24, daha darda 12). Gece yarisi gecince dunun saatleri seriden dusmez. Bugun icin maliyet
  taramasi yoksa serit "maliyet bugun taranmadi · dun $X" yazar (dunun tutari kaybolmaz); panel taramayi kendisi
  baslatmaz (`beyin maliyet`).
- **Sakin panel gercekten sakin:** baslikta canli noktasi artik nabiz atmaz (veri tazeyse yesil, bayatsa sari); hareket yokken
  saat dakika hassasiyetinde, veri 5/15 sn arayla tazelenir (`r` hemen tazeler), KANATLAR bolumu onbellekte. Olculen (bos
  fixture, 16 cekirdek, 208 sn): ortalama %4,7, yerlesik durumda %1,8-3,5 tek cekirdek. Calisan ajan varken (doner simge,
  120 ms kare) ~%20. Kare suresi (-Olcum 40, 120/210 sutun): ortalama 38-41 ms, p95 58-60 ms. Kaynak olcumu yuk altinda
  bos donerse son iyi olcum 10 dk kalir; bellek alarmi gidip gelip nabzi bastan baslatmaz. Cizim onbellekleri 2000 satirla sinirli
  (eskiden 8000). Bosta saatlerce acik kalan panelde ozel bellek ~5,5 MB/sa dogrusal buyuyordu; sanal saatli 3 saatlik
  testte panelin kendi durumu sinirli kaldi, buyume CLR yigininin geri verilmemesindendi: hareket yokken 10 dk'da bir tam
  toplama (buyuk nesne yigini sikistirmasiyla). Canli izde ozel bellek 68+ dk boyunca 129-131 MB duz. Olmayan kosu/oturum
  klasorunde Get-ChildItem artik her tazelemede hata kaydi birakmaz.
- **Calisan ama henuz adimi olmayan oturum:** transkripti bulunan yeni oturumda balon artik yanlislikla "transkript
  bu makinede yok" demez; "henuz arac adimi yok · ilk yanit bekleniyor" yazar.
- **Kosu panosu basligi:** uzun depo adi dar pencerede saati ve sag kenari itmez; baslik genislige gore kesilir.
- **Olaylar Turkce:** gercek makbuz adlari eslendi (vektor gomme / Ollama yok, `COMPILE_HATA_<neden>`,
  `FLUSH_HATA_<neden>`, flush mesgul/ertelendi, `ayar/*`, denetle, bahcivan, niyet, guncelle). Gurultu olan Laya golge
  atlandi/abstain olaylari gizlenir. Tanimsiz bir betik adi ham yazilmaz; Turkce ad ya da temizlenmis metinle gelir.
- **Bellek alarmi:** commit %85 ve ustunde TESHIS satiri ayrilmis bellege gore en buyuk 3 sureci adlariyla listeler
  ("bellek (commit) %91 · en cok: codex 2,2 GB, ...") ve `beyin bekci` ipucunu verir. Eski aktarim teshisi artik
  "oku; kapatma komutunu satirda c ile kopyala" der (c kopyalar, kapatmaz).
- **Tasarim incelemesi:** KAYNAK karti hatada basliginda da ✕ tasir (yalniz renge dayanmaz); dar ekranda BUGUN
  maliyet parcasi kisalir; sekme sayaci "Ajanlar 3"; son kosu durumu Turkce ("iptal edildi"); `f filtre`; eski
  aktarimda yalniz yas hucresi amber; maliyet kartinda "%77'si 200K+ baglamda".
- **Guvenlik:**
  - Ekrana yazilan her satir son bir korumadan gecer: yalniz SGR renk kodlari (`ESC[...m`) kalir; OSC (pencere
    basligi), imlec/ekran silme, C1 kontrol ve cift yonlu (bidi) karakterler silinir.
  - `c` panoya kopyalama tur basina tam eslesen beyaz liste kullanir: yalniz `beyin aktar -Tamam <id>`,
    `beyin takim <izle|durum|status|collect|integrate|verify|resume|cleanup> [--run] R... [TASK-n|--wait|--recheck]`,
    `beyin pano show --task TASK-n`, yetim karti iptal komutu, `onayla TASK-n`, `baslat R...`, `birlestir R...`,
    `claude --resume <id>`, `codex resume <id>` ve `beyin bekci|maliyet|doktor|aktar` kopyalanir. Eski "beyin
    <her sey>" kalibi kalkti; ajan metninden gelen kuyruk ("· beyin guncelle -Uygula" gibi), Unicode rakam ve
    kabuk islecleri reddedilir.
  - Maskeleme guclendi: JSON `password/token/secret/cookie` alanlari, `Cookie:` basliklari, `sig`, `signature`,
    `session_id`, `sid`, `access_token` parametreleri; ev dizini `~` olur.
  - Kosu panosu, tirnak ya da `;` iceren ya da bicimi bozuk kosu/kart kimligini reddeder (`gecersiz kosu/kart
    kimligi`); bicimi `[A-Za-z0-9._-]{1,64}` disinda kalan (kontrol karakterli dahil) isci gorev kimligi hicbir dosya
    yolunda kullanilmaz. Balon metni ust siniri 400 karakter (ekran kendi genisligine keser).

## 1.5.1 - Merkez: canli etkinlik, sakin islemci, ic ice surec yok, QA duzeltmeleri

Uc uzman ajanin (QA lideri, performans denetcisi, tasarim incelemecisi) bulgulari:

- **Ic ice surec yok:** yeniden yukleme eskiden yeni panel surecini iceriden baslatip bekliyordu; her yayin bellekte
  135-205 MB'lik bir surec birakiyordu (11 saatlik panelde dort surec zinciri). Simdi kucuk bir baslatici dongusu
  paneli acik sekmesiyle yeniden baslatir (cikis kodu 75); bellekte en cok baslatici + bir panel kalir.
- **Islemci:** bostaki panel cekirdegin ~%35'ini yiyordu (her 120 ms'de butun kare). Simdi: canlanmayan bolumler
  (BUGUN, kartlar, SIRADA/TESHIS, pano/aktarim, olaylar) veri degismedikce yeniden kurulmaz; ajan satiri saniyede bir
  kurulur, yalniz doner simge ve nabiz yerlestirilir; olcum/kesme/satir onbellekli; hareket yokken kare saniyede bir
  (tuslar yine aninda); aktarim listesi (426 dosya, 20 sn'de bir ~400 ms) yalniz klasor degisince okunur; 7 gunden eski
  kosu kayitlari okunmaz.
- **Canli etkinlik seridi:** her calisan ajanin satirinda son 2 dakikanin etkinligi (kimlik renginden yesile); yeni
  olayda son hucre atar. Ozdes tarama cubuklari kalkti: kim gercekten is yapiyor, kim takili, bir bakista.
- **Anlamli hareket:** hata rozeti 60 sn, onay rozeti 30 sn atar sonra sabit (alarm yorgunlugu yok); baslik koseleri
  en agir durumun renginde; calisan kosunun guncel adimi atar; BUGUN sayilari yeni degere yuvarlanir.
- **Temiz akis:** ayni ajanin ardisik rutin olaylari tek satir ("✎ özet ×8 · ⇄ aktarım ×4  20:31–22:16");
  gorulmemis olay sayaci yalniz anlamli olaylari sayar (99 ust sinir).
- **Kartlar:** bos KOSULAR/ONAYLAR kartlari tek sessiz satira iner; maliyet kartinda 7 gunluk harcama seridi; ajan
  egilimi sabitse "sabit N", degisiyorsa farki gosterir; eski maliyet taramasi uyari renginde ve TESHIS'te tazeleme
  komutu (sabahki kismi rakam dunun tam gunuyle kiyaslanmaz).
- **QA duzeltmeleri:** secim ekran disina tasarsa liste kayar (gorunmeyen satir kopyalanmaz); engelli isci teshis alir
  ve kanatta "aktif" sayilmaz; kosu panosu basligi/isci tablosu alanlari temizlenir ve kesilir (OSC/ANSI enjeksiyonu,
  tasma); tek olayli gunde "OLAYLAR (9)" hatasi; 32+ karakterlik proje adlari "***" maskelenmiyordu; 90 sutundan dar
  pencerede net uyari; "sigmadi" bildirimi kismen gizlenen bolumleri de sayar; kosu kaydi silinmis kart yetim; bozuk
  maliyet dosyasi kareyi dusurmez; ortadan kisaltilan uzun komut (bas + son gorunur).
- **Hata SIRADA'da:** aciklama baslikta, komutu kopyalanabilir "ilk adim" olarak.

## 1.5.0 - Merkez: sekmeler, Aurora paleti, ajan ayrintisi, BUGUN, panoya kopyalama

- **Sekmeler:** 1 Genel, 2 Ajanlar, 3 Kosular, 4 Olaylar (`Tab` / `1`-`4`). Dar ekranda her sey
  tek sayfaya sigmak zorunda kalmaz; sekme cipinde calisan ajan, acik kosu ve gorulmemis olay sayisi.
- **Ajan ayrintisi** (`Enter`): son 5 arac adimi, model, baglam cubugu, oturum suresi, "siranı bekliyor"
  suresi, bugunku maliyet, surdurme komutu. 170 sutun ve ustunde yan panel, daha darda satir ici.
- **BUGUN seridi** ve Olaylar sekmesinde bugun/dun tablosu: oturum, ozet, commit (git calistirmadan
  reflog'dan), yayin, derleme, hata, Claude maliyeti ve saatlik etkinlik. "dun" = dunun ayni saatine kadar.
- **`c` panoya kopyala:** secili satirin guvenli komutu (aktarim kapatma, yetim kart iptali, teshis komutu,
  oturum surdurme, onay satiri). Beyaz liste, kabuk islecli metin reddedilir, satir sonu eklenmez.
- **Aurora paleti** ve ortak cizim katmani `beyin-ciz.ps1`: renk anlam rolu olarak tek yerde, olculmus
  kontrast (soluk metin 4.3:1, cerceve 2.4:1; eski cerceve gercek ekranda gorunmuyordu). Zemin `BEYIN_MERKEZ_ZEMIN`:
  `osc` (Windows Terminal sekmesi laciverte boyanir, cikista geri alinir), `boya`, `kapali`.
- **Anlamli hareket:** uyari rozeti ve uyari durumundaki SIRADA artik sabit (yalniz hata nabiz atar),
  baslik noktasi yalniz veri bayatsa atar, cubuklar yumusak gecisle dolar, yeni olay/durum degisimi 2.5 sn parlar.
- **Simge politikasi:** emoji yalniz bolum/kart basliginda; satir ici durum tek hucreli simge. Ajan metnindeki
  ✅ ❌ ⚠ gibi BMP emojiler guvenli simgeye cevrilir; kesim emoji ciftini bolmez.
- **Kosu panosu (takim-izle) hatalari:** Windows Terminal'de 2 hucre cizilip yanindaki harfe binen
  ⚠ ✔ ✖ ▶ ⚙ ℹ ⟡ simgeleri, tam genislikteki satirda sag kenari silen `ESC[K`, kesimde sonraki metne sizan
  renk, `.Length` ile olculen sarma (CJK/emoji tasmasi), koyu zeminde gorunmeyen ░ cubuk izi ve kart
  satirinin sag bosluğu giderildi; tek kare modu (`-Tek`) ve testleri eklendi.
- **Diger:** durdurulan (aborted) isci kosu ozetinde sorunlu sayilmaz (durum kurali ile tutarli); kendini
  yeniden yukleme yalniz butun motor dosyalari 3 sn oturduktan sonra (yayin sirasinda karisik surum yok).

## 1.4.8 - Merkez: yetim kartlar, izin bekleyen oturumlar, sikisik kanatlar

- **Yetim kart:** kosusu iptal/basarisiz/ana dalda olan acik pano karti artik "bekliyor" degil
  `yetim` gorunur; TESHIS kapatma komutunu verir (`beyin pano transition ... --status cancelled
  --reason ...`). Incelemedeki (`review`) kart yetim sayilmaz: o senin `onayla` satirini bekler.
- **Uzun islem:** 2+ dk tek arac/dusunce kaydinda kalan lider `◷ uzun işlem` gorunur; 5+ dk ise
  mavi bilgi satiri "izin onayi bekliyor olabilir" der. Bilgi satiri uyari sayilmaz, ilk adim olmaz.
- **Kanatlar:** tek ajanli kanat tek satir (baslik + ajan), sira sabit (once dikkat isteyen, sonra
  ad; eskiden nabza gore her karede yer degistiriyordu). Dar ekranda aktarim ve olaylar sigar.
- **SIRADA:** ilk adim komutu kesilmez, sarilir (kesik komut kopyalanamiyordu).
- **Pano satiri:** takim kartlari repo · kosu kimligi · rol · ilk dosya ile ayirt edilir.
- **Balon** ekran genisligini doldurur (kaynakta 64 karakter kesimi 160'a cikti).
- **Olay akisi:** zamanli gorev, copcu, bagla, maliyet, bekci, onay atlandi/yok olaylari Turkce;
  bilinmeyen olayda betik adi tekrari ("zamanli · zamanli ok") yok.
- Baslik "etkinlik … 0 kayit" yerine `motor … olay` (motor makbuzu sayar, ajan mesajini degil);
  egilim grafigi 3 ornek birikmeden cizilmez; `5,3 milyar jeton`; alt bilgi `a boştakiler (+N)`.

## 1.4.7 - Merkez: daha akici cizim

- Bir kare ~180 ms yerine ~100 ms: ajan metni temizligi (saf islev, ~10 regex) sonucu
  onbellekten gelir (18 kat), Pad sigan metni bir kez olcer, mini grafik pipeline kullanmaz.

## 1.4.6 - Merkez: egilim grafikleri ve bir bakista okunur panel

- **Egilim grafikleri (sparkline):** baslikta son 2 saatin sistem etkinligi (10 dk'lik
  dilimler, makbuz sayisi); AJANLAR ve KAYNAK kartlarinda panel acik kaldikca biriken
  calisan ajan ve commit egilimi.
- **Baslik:** uyari/hata rozeti nabiz gibi atar; "son olay N sn" gostergesi, veri 2 dk+
  bayatsa nokta kehribar olur (pano canli mi, yalniz saat mi akiyor ayirt edilir).
- **SIRADA:** "hata yok · N uyari bekliyor"; kopyalanacak komut satirin en parlak ogesi.
- **Tarama hizi nabza bagli:** taze ajan hizli, yavas olan yavas, 60 sn+ sessiz ajanin
  cubugu donar (takilan ajan sayi okumadan gorunur). Calisan ajanin yasi tazeyse yesil.
- **Aktarimlar:** yas isisi (3 gun+ kalin sari, proje adi da), konu parlak / ayrinti soluk.
- **Kartlar:** sari kenar yalniz hatada; uyarida yalniz baslik ve `▲`; sakin ONAYLAR `✓`.
- **Tus satiri:** tuslar vurgulu, `a` basta; bosta kanat satirindaki tekrar ipucu kalkti.
- **Gizlilik:** ev dizini her yol biciminde (tek/cift ters bolu, /c/Users) `~` olur.

## 1.4.5 - Merkez: canli, akici, emojili panel

- **Canli:** calisan ajanin yaninda gidip gelen tarama cubugu (her ajan kendi fazinda),
  baslikta nabiz gibi atan "canli" noktasi, uyari/hata varken SIRADA seridi nabiz gibi
  atar. Kare araligi 250 -> 120 ms.
- **Renk gecisli cubuklar:** AJANLAR turkuaz -> yesil; commit kullanimi yesil -> sari -> kirmizi isinir.
- **Emoji:** bolum ve kart basliklari (🧭 🩺 🏢 🏃 📋 📨 📜 🤖 💾 💰 🔔), saglik rozeti 🟢/🟡/🔴/🔔,
  teshis 🔴/🟡. Yalniz her terminalde 2 hucre cizilen emojiler kullanilir; Windows Terminal'de
  harfin ustune binen belirsiz simgeler (⚠ ✔ ✖ ▶ ⏸) metin karsiliklariyla degisti.
- **SON OLAYLAR:** motor makbuzlarindan canli akis (ozet yazildi, aktarim, onay, yayin,
  kill guard reddi, hatirlanan kavram); gurultu atilir, ayni ajanin ardisik olaylari xN
  birlesir. Ekranda kalan bos yuksekligi doldurur, baska bolumu disari itmez.
- **Hiz:** bir kare 1,1 sn yerine ~0,1-0,2 sn (genislik olcumu regex, kesme parca parca,
  Get-Command onbellekte); aktarim/kaynak 20 sn'de bir, olay akisi yalniz makbuz buyuyunce
  okunur (tam tazeleme 475 -> ~100 ms). Kanatlar iki sutuna yalniz 200+ sutunda bolunur.

## 1.4.4 - Merkez: gercek terminalde dogrulama duzeltmeleri

- Tek kanat varken ekran yanlislikla iki sutuna bolunup sag yarisi bos kaliyordu
  (PowerShell tek ogeli diziyi acinca .Count ajan sayisini veriyordu); duzeldi.
- Pano bos ya da aktarim yoksa iki liste yan yana konmaz (bos sutun kalmaz).
- Ilerleme cubuklarinin bos kismi koyu dolu blokla cizilir; eskiden tarama
  deseni koyu zeminde gorunmuyordu.
- Bagimsiz dogrulama: xterm.js 5.5.0 ile 90/120/170/210 sutun, canli ve kenar
  durumlarinda 8 karenin hepsinde cerceve kapali, tasma yok.

## 1.4.3 - Merkez: eksiksiz ve okunur panel

- **Kartlar satiri tam doldurur** (sagda bosluk kalmaz) ve ucuncu satir kazandi:
  Claude/Codex sayisi, son biten kosu, commit GB, sessiz oturum, 200K+ baglam
  maliyet payi, en eski aktarim. Uyari/hata durumundaki kartin kenari o renkte.
- **SIRADA celiskisi giderildi:** uyari varken "her sey yolunda" yerine
  "sorun yok · N uyari" ve ilk adimin komutu yazar.
- **Inceleme kosusu** (salt okunur, raporlar toplandi) adim cizgisi `topla`da
  biter; sef'in `--covers` ile kapsadigi isci "1 sef kapsadi" olarak gorunur.
  Karari `fail` olan isci cubukta kirmizi (eskiden sari) sayilir.
- **Kanatlar:** bostaki oturumun eski "dusunuyor" balonu gizlenir; Codex kisa
  kimligi son 4 haneden (UUIDv7 oneki cakisiyordu); balonda ev dizini `~`;
  "sakin" yerine "bosta"; bosta kanat listesi sigmazsa `+N`.
- **Aktarimlar:** en eski ustte, kisa kimlik (`-Tamam` icin), 3 gunden eski
  satir uyari renginde, hedefsiz aktarim "her yer". Teshis sayiyi ve en eskisini yazar.
- Dar ekran ozeti iki satir; uzun teshis satiri ikinci satira sarilir;
  tus satiri gizli bosta ajan sayisini soyler; `-Tek -Aktifler` canli varsayilan
  gorunumu cizer.

## 1.4.2 - Merkez: sag kenar, kart genisligi, inceleme kosusu rozeti

- **Sag kenar artik kaybolmuyor.** Satir tam pencere genisligindeyken satir sonu silme komutu son sutunu (cercevenin
  sag kenarini) siliyordu (Windows Terminal'in kaydirma-bekliyor durumu). Tam genislikteki satira silme komutu yazilmaz.
- **Kartlar en az 36 hucre.** Cok genis ekranda alti kart tek satira sikisip metni kesiyordu; artik uclu satirlara bolunur.
- **Inceleme kosusu rozeti.** Raporlarini teslim etmis salt okunur bir koşu kapatildiginda IPTAL yerine
  'RAPORLAR ALINDI' rozetiyle gorunur.
- **Web balonu.** Codex web araci yalniz gercek bir arama sorgusu varsa sorguyu gosterir (ref_id gibi degerler gizlenir).

## 1.4.1 - Merkez: kosu panosu gorunumu

- **Beyin merkez yenilendi.** Dis cerceve, saglik rozeti, ozet kartlari ve SIRADA satiri sistem durumunu hizla okunur kilarken; ONAY BEKLIYOR bandi kullanici kararlarini baglamiyla one cikarir.
- **Kosu ayrintilari eklendi.** Alti asamali ilerleme cizgisi, durum rozeti, isci ilerlemesi ve sonraki adim; kosu ozetinde degisen dosya sayisi, token kullanimi, sure ve baslangic bilgisiyle birlikte gorunur. KANATLAR, PANO, AKTARIMLAR ve TESHIS ekranin bolumleri olarak duzenlendi.
- **Yenileme dongusu hizlandi**; hizli canli veriler ile onbellekli yavas ozetler ayrildi.
- Dar ekran genislikleri (90/120/170) icin cizim testleri eklendi; dolu veriyle cizim sonraki adimda.
- Calisma takim kosusuyla yapildi; ardindan tasarim, kod, guvenlik ve performans incelemeleri gerceklestirildi.

## 1.4.0 - Beyin merkez: tum sistemin tek izleme ekrani

- **Yeni komut `beyin merkez` (`-Sekme`).** Liderler (Claude/Codex oturumlari), takim kosulari ve
  Codex iscileri, onay bekleyen satirlar, pano kartlari, aktarimlar, kaynak, 7 gunluk maliyet ve
  teshis seridi tek ekranda. Projeler kanat kutulari; isi olan ajanlar ustte, bostakiler tek satirda.
  Yalniz okur, hicbir sey yazmaz.
- **Tek durum kurali.** Ajan durumu kanittan tek yerde turetilir (surec, transkript nabzi, kart,
  kosu kaydi, gozetmen) ve kaynagiyla birlikte gosterilir; bayat durum ⌛ ile isaretlenir. Oturum
  dosyasi yalniz kullanici mesajinda yazildigi icin nabiz artik transkriptin son kaydindan okunur.
- **Etkinlik balonu.** Her ajanin son eylemi transkriptin kuyrugundan okunur (Claude ve Codex
  bicimleri; dosyanin yalniz son 64 KB'si, onbellekli), 64 karaktere kisaltilir ve sirlar maskelenir.
- **Odak.** Enter isci panelini acar, `k` kosu panosunu; onay ve hata olaylari Windows bildirimi verir.
- Kavramlar AgentSpace ofis davranis spec'inden (durum onceligi, masada/geziniyor ayrimi, balon,
  teshis seridi, iki hizda yoklama); kod, sprite ya da gorsel alinmadi.

## 1.3.6 - Panelden isci paneli ve kota sonrasi kendiliginden devam

- **1-4 tuslari.** Kosu genel gorunumunde 1-4 tuslari o isciye ait paneli yeni Windows Terminal sekmesinde
  acar; alt satir hangi tuslarin gecerli oldugunu ve sonucu gosterir.
- **Kota sonrasi kendiliginden devam.** Kota yuzunden duran kosuda SIRADA satiri artik
  `beyin takim resume --run <runId> --wait` onerir: AgentChef 1.7.7 sinir mesajindan sifirlanma saatini
  okur, bekler ve kosuyu surdurur.

## 1.3.5 - Kosu paneli sagligi, bildirim ve gomme karantinasi

- **Windows bildirimi.** Kosu genel gorunumu (`beyin takim izle <runId>`) acikken kosu senden bir sey
  bekledigi ya da bir sorun ciktigi anda tek bildirim gelir: onay bekliyor (`baslat` / `birlestir`), isci
  bitti, kota siniri, dogrulama ya da butunlestirme dustu, gozetmen durdu. Panel acilirken zaten var olan
  durumlar bildirilmez. Kapatmak icin: `beyin ayar BEYIN_BILDIRIM kapali`.
- **Gozetmen durdu rozeti.** Uyku, cokme ya da yeniden baslatma sonrasi kosu `running` gorunup gozetmeni
  yoksa (nabiz 60 sn'den eski, surec yok) panel "GOZETMEN DURDU" rozetini ve SIRADA satirinda
  `beyin takim resume --run <runId>` komutunu gosterir (AgentChef 1.7.6 kurtarmasi).
- **Panel hatasi artik gizlenmez.** Cizim hatasi eskiden sessizce yutuluyor, donmus panel canli gibi
  gorunuyordu. Simdi son satirda hata sayisi ve son basarili cizimin yasi kirmizi rozetle gorunur.
- **Gomme karantinasi.** `beyin gom` sirasinda bir parti dusunce notlar tek tek denenir; tek basina da
  gomulemeyen not tum kosuyu durdurmaz. Eski vektoru varsa korunur ve bir sonraki kosu yeniden dener;
  yoksa o kosuda indekse girmez. Cikti satiri `karantina=N (...)` ile hangi notlar oldugunu yazar.
  Ollama tamamen yoksa davranis eskisi gibidir: kosu durur, eski indeks korunur.

## 1.3.4 - Kota sonrasi devam ve kill guard son acigi

- **Kota dolunca koşu sürer.** AgentChef 1.7.3'un `resume` komutuyla: `beyin takim resume --run <runId>`.
  Kosu panosu kota yuzunden duran kosuyu "KOTA SINIRI" rozetiyle gosterir; SIRADA satiri `resume`
  komutunu onerir (vazgecilirse `collect`).
- **Kill guard:** `Start-Process <claude> -ArgumentList '-p',...` bicimi de alt ajan oturumu sayilir
  (1.3.3'te bilinen sinir olarak kalmisti).

## 1.3.3 - Guvenlik ve saglamlik turu

Bagimsiz bir guvenlik denetimi ve iki kod incelemesinin Beyin tarafindaki bulgulari:

- **Onay taklidi kapandi.** Ajan kendi kabugundan alt ajan oturumu acip (Claude print modu ya da Codex exec)
  kendi "kullanici" satiriyla `baslat` / `birlestir` / `onayla` uretebilirdi; kill guard artik bu cagrilari
  reddeder (yalniz cagri konumunda: commit mesaji ya da heredoc icinde gecen metin engellenmez).
- **Dosya araclari da korunuyor.** Claude'un Write/Edit/MultiEdit/NotebookEdit araclari kill guard'in
  disindaydi; onay kaydi bu araclarla dogrudan yazilabiliyordu. Artik onay kayitlari, korunan PID listesi ve
  `~\.beyin` ayar/kesif dosyalari bu araclarla yazilamaz; kill guard ajan komutuyla kapatilamaz.
  Kayitli kurulumlar icin: `kur.ps1 -KillGuard` (Claude eslestiricisine dosya araclari eklenir).
- **Onay kancasi fail-closed.** Kosu kaydi okunamazsa onay yazilmaz (eskiden yaziliyordu); CRLF ile biten
  satirlar da taninir; onay makbuzuna oturum kaynagi bayraklari dusulur.
- **AgentChef kesfi guvenli ve hizli.** Taranan klasor git deposuysa origin adresi `agentchef` deposunu
  gostermeli (yedek/kopya/ilgisiz depolar elenir); esitlikte on-surum kaybeder; onbellek 24 saatte yenilenir,
  oturum acilisi bulunamayan AgentChef'i 10 dk boyunca yeniden taramaz.
- **Panel:** bos alanlar sahte cakisma/dosya/isci gostermez (PS 5.1 `@($null).Count`), calisan isci suresi
  UTC hatasi duzeldi, eksik onay saati bozuk tarih gostermez, "sandbox engeli" yalniz Codex'in `spawn EPERM`
  imzasinda.
- Oturumlar arasi mesajlasma icin `beyin aktar` (SendMessage kullaniciya her seferinde "Deliver" onayi cikarir).

## 1.3.2 - Beyin + AgentChef her makinede

Temiz profil provasi (sahte ev klasoru, iki depo GitHub'dan sifirdan) ve iki bagimsiz denetim, yeni bir
kullanicinin takim moduna ulasamadigi yerleri cikardi. Hepsi duzeldi:

- **AgentChef artik her yerde bulunur.** Yalniz `~\agentchef*` taraniyordu; README'ye uyup kodu Belgeler'e
  ya da `source\repos`'a klonlayan kullanicida `beyin pano`/`takim`/`bekci` dusuyordu ve hata mesaji
  yazarin kendi makinesindeki `Desktop\codex-chef` yolunu gosteriyordu. Simdi sira: ayar
  `BEYIN_AGENTCHEF_KOK` > ortam `AGENTCHEF_ROOT` > onbellek > tarama (ev, Belgeler, Masaustu, `source\repos`,
  `src`, `dev`, `code`, `kod`, `projects`, `repos`, `git`, `github`; bir seviye; `package.json` adi `agentchef`).
  Bulunamazsa tek, anlasilir mesaj: depo adresi, kurulum komutu ve `beyin ayar` satiri.
- **`beyin takim plan` panoyu kendisi olusturur.** Yeni kullanicinin ilk plani "Board state file does not
  exist" ile dusuyordu (`beyin pano` olusturuyordu, `takim` olusturmuyordu).
- **Onay kancasi dogru anda yazar.** `baslat` yalniz planlanmis, `birlestir` yalniz dogrulanmis kosu icin
  kaydedilir; erken satirda ajan nedenini soyler (eskiden Beyin onayi gecerli sayiyor, motor exit 3 veriyordu).
  Kosu kimligi kayittan alinir (buyuk/kucuk harf farki motoru reddettirmiyor).
- **Isci tanima** motorun kart kimligi deseniyle ayni (`TASK-A1` gibi kimlikler artik isci sayilir).
- **Windows Terminal yoksa** motorun izleyicisi kapatilmaz, kullaniciya `status` ile izlemesi soylenir.
- **`AGENTCHEF_TEAM_MODE=off`** iken acilista "Takim modu hazir" ipucu gosterilmez.
- **Kurulum (`kur.ps1`)** `CLAUDE_CONFIG_DIR` ve `CODEX_HOME`'u izler (eskiden hep `~\.claude`/`~\.codex`);
  sonda ORTAM bolumu: Claude Code, Codex, Node, Windows Terminal ve AgentChef var mi, yoksa ne yapilir.
- **Belgeler:** README'ye "AgentChef ile takim modu", KILAVUZ'a bolum 13 (kurulum, ilk kosu, onay satirlari,
  sinirlar); gereksinimlerde Node (pano/takim/bekci icin zorunlu), AgentChef ve Windows Terminal.
- Kucuk: `queued` isci calisiyor sayilir; doktor ve bekci AgentChef yokken ayni anlasilir mesaji verir.
- `beyin takim durdur <runId>` calismiyordu (motor `--reason` ister); simdi varsayilan neden verilir.
- `beyin pano show` bos kasada ham ENOENT veriyordu; pano yoksa olusturulur, bos liste doner.

## 1.3.1 - Isci paneli

- `beyin takim start` artik her isci icin **premium isci panelini** (`motor/scripts/takim-izle.ps1`) Windows
  Terminal sekmesinde acar; motorun ham `watch` sekmesi kapatilir (`AGENTCHEF_TEAM_PANE=off`). Panel motorun
  kosu kaydini ve iscinin `events.jsonl`'ini YALNIZ okur: durum bandi, su an + son soz, dogrulamalar | dosyalar,
  cozulmemis hata, sade akis; `t` dusunme, `e` akis, bosluk dondur, `q` cikar. Sekmeyi kapatmak isciyi durdurmaz.
- Yeni fiil: `beyin takim izle <runId> [TASK ...]` panelleri (yeniden) acar. Ayar `BEYIN_TAKIM_PANEL`:
  `on` (varsayilan) | `motor` (motorun kendi izleyicisi) | `off` (sekme acma; testler boyle kosar).
- Ilk gercek cok rollu kosuda (2026-10-13, 3 isci) ogrenilenler: Codex'in Windows `unelevated` sandbox'i
  `node --test` alt sureclerini `spawn EPERM` ile engeller (openai/codex #47868); isciler testlerini
  `node --test --test-isolation=none` ile kosmali, son soz motorun entegrasyon kontrolunde.
- **Kosu panosu** (ayni betik, yalniz `-Run`): tum takim tek ekranda - durum bandi, isci tablosu (TASK, rol,
  durum, sure, son olay, dosya, verdict), asama cizgisi (plan > start > collect > integrate > verify > merge) ve
  `SIRADA` satirinda sefin bir sonraki komutu. `beyin takim start` once kosu panosu sekmesini, sonra isci
  sekmelerini acar; `izle <runId> pano` yalniz kosu panosunu acar.
- Panel v12: Catppuccin Mocha paleti (tek vurgu rengi + uc durum rengi), cerceveye gomulu bolum basliklari,
  durum = glif + sozcuk (calisiyor sari, bitti yesil, hata kirmizi, `rejected_content` = icerik reddi),
  Turkce is adlari, Latin disi isci notlari gizlenir (`Yabanci`), kare degismediyse yeniden cizilmez (titreme yok).
- Panel v13 (2026-10-14, kullanici istegi "stat/widget kartlari, process bar, Turkce, premium"): kosu panosunda
  ASAMA ilerleme cubugu (n/6, yuzde, kirik asama kirmizi) ve alti kart (ISCILER bitti/toplam + mini bar, JETON
  giris/cikis/onbellek payi, SURE kosu + isci basina ortalama, KONTROL gecen/toplam, DOGRULAMA verdict + saat,
  DOSYA degisen dosya + teslim commit'i), isci tablosunda Turkce rol/durum/son olay; isci panelinde alti stat karti
  (SURE, JETON, KOMUT basarili/basarisiz, DOSYA, TEST, SON OLAY), Turkce rol ve pano durumu, yamali arka plan
  kutulari kalkti; kartlar dar ekranda satirlara boluunur (120 sutunda 3'lu, 100'de 2'li). Sure birimleri
  "sn/dk/sa" (eski "6d 6s" gun gibi okunuyordu).
- Panel v14-v15 (2026-10-14, tasarim incelemesi 12 madde): paneller dosyalari FileShare ReadWrite+Delete ile okur
  (motorun atomik yazmasini engellemez; R20261014-753a'da gozetmen EPERM ile dusmustu); rozet verdict'e gore
  (UYARIYLA DOGRULANDI); ASAMA satirinda onaylar ve olay cizelgesi; kartlar karar sirasiyla (DOGRULAMA, KONTROL,
  ISCILER, JETON, SURE, DOSYA), asama sureleri, bolunmus renkli isci cubugu; isci tablosunda sure cubugu, commit kodu,
  "kismen x/y"; butunlestirme tek satir ozet + [d] ayrinti; sandbox engeli (spawn EPERM) sari ve ayri sayilir;
  110 sutun altinda kompakt kartlar; terim birligi (butunlestir / ana dala al / denetim).
- Acilis ipucu: motor kuruluysa ve acik kosu yoksa sef oturumu `[Hafiza]` satirinda "Takim modu hazir" gorur
  (iki+ yazma kapsamina yayilan isi `beyin takim plan` ile iscilere bolme hatirlatmasi; baslatma yine kullanicinin
  `baslat <runId>` satiriyla). Isci oturumlarinda gosterilmez.
- `beyin takim` motorun deneysel opt-in bayragini (`AGENTCHEF_TEAM_MODE=experimental`) kendi surecinde verir:
  bayraksiz terminalden `start` "team-mode-disabled" ile dusuyor, `doctor` 9/10 veriyordu. Ortamdaki farkli bir
  degere dokunmaz. AgentChef 1.6.0 ile bayrak gereksizdir (takim modu herkese acik); `AGENTCHEF_TEAM_MODE=off` kapatir,
  sarmalayici bu degere dokunmaz.

## 1.3.0 - Takim kosusu: Claude sef, Codex isciler

**Yeni:**

- **`beyin takim <komut>`** - AgentChef `team-run.mjs` sarmalayicisi (AgentChef 1.5.0+ gerekir).
  Sef = kullanicinin konustugu Claude oturumu; 1-4 Codex iscisi (`codex exec`) her biri kendi git
  worktree'sinde, kendi pano kartiyla, gorunur terminal sekmesinde calisir. Komutlar motorla
  birebir (`plan | start | status | collect | integrate | verify | merge | pause | resume | abort |
  cleanup | doctor`); Beyin fiilleri `durum`, `baslat`, `birlestir`, `durdur`, `maliyet`.
- **Iki insan onayi, sohbete tek satir:** `baslat <runId>` (isciler baslasin) ve `birlestir <runId>`
  (ara dal `takim/<runId>` senin daline girsin). `onayla TASK-x` gibi: kullanicinin GERCEK
  mesajinda yakalanir, dosyaya duser, 7 gun gecerli, tek kullanimlik; ajan mesaji, sentetik tur ve
  isci oturumu onay SAYMAZ. Motor onay uretemez; `start`/`merge` onaysiz exit 5.
- **Isciye adresli aktarim (sema v3):** `beyin aktar "..." -Isci TASK-x` yalniz o isciye gider;
  genel `-Kime codex` mesaji iscilere dusmez. Isciden gelen mesaj `codex/TASK-x` etiketli.
- **Isci oturumu:** acilista vault baglami yerine kisa `[Hafiza: Takim]` blogu (worktree, push yok,
  kapsam disi dosya yok); toparlama atlanir (4 isci x 3 flush dongusu yok); kapanista sefe tek
  "isci bitti" brifingi; `beyin takim maliyet <runId>` kart basina jeton.
- Turetilmis gorunum `10-command-center/takim.md`; `beyin doktor` `takim` satiri; `bekci` iscileri
  kosu/kart ile listeler ve kapatmayi yalniz `beyin takim durdur` ile onerir (taskkill asla).

**Duzelen (1.2.1'den sonra bulunan):**

- **Ozetleyici reddedince serbest metin gunluk loga yaziliyordu.** Ozet biciminde
  (`**Ne konusuldu:**`) degilse artik loga YAZILMAZ, isaret ilerlemez, is en fazla 3 kez yeniden denenir.
- **Kanca testleri gercek makbuza sahte onay satiri yaziyordu** (52 satir temizlendi); testler
  artik gecici vault'ta kosar.
- **Doktor `injection uyarisi`** gozden gecirilmis gunleri (yanlis pozitif) sorun saymaz.

---

## 1.2.1 - Claude ile Codex konusabiliyor

**Duzelen (sessizce yanlis davraniyordu):**

- **Codex, Claude'un aktarimlarini hic gormuyordu.** Vault disinda bir ajan yalniz gonderenin
  proje adi kendi klasoruyle ayni olan aktarimlari goruyordu; Beyin klasorunden Codex'e yazilan
  mesaj codex-chef klasorundeki Codex'e hic ulasmadi. Artik aktarim hedef ajanin her proje
  klasorunde gorunur; gonderen isterse `-Hedef <proje>` ile sinirlar.
- **Ayni mesaj iki kez geliyordu.** Acilista gosterilen aktarim ilk komutta tekrar
  cikiyordu, paralel komutlarda cift geliyordu. Artik bir mesaj bir oturumda tek kez gosterilir.
- **Acilista uzun mesaj kayboluyordu.** Bloga sigmayan mesaj gosterilmeden "goruldu"
  sayiliyordu. Artik ilki kisaltilarak gosterilir, sigmayan sonraki sefere kalir.
- **Ajanlar `beyin` ciktisinda Turkce karakterleri bozuk goruyordu.** Komut ciktisi bir
  ajana gidince artik duz UTF-8; terminal ayarlarina dokunulmaz.
- Bos metinle gonderim, kapali ya da baska ajana yazilmis soruya yanit ve celisen bayraklar
  sessizce gecmek yerine acik hatayla reddedilir. Sinirda kesilen bir anahtarin maskeden
  kacmasi giderildi (maske artik kisaltmadan once).

**Yeni:**

- **Calisirken teslim:** hedef ajan calisiyorsa yeni aktarimi bir sonraki komutunda gorur;
  kullanici mesajini beklemez. Kill guard'in zaten kayitli kancasini kullanir: yeni kayit ya
  da Codex'te yeniden `/hooks` onayi gerekmez (kill guard girdisi bir kez onaylanmissa).
- `beyin aktar "..." -Yanit <id>`, `-Bekle <id>`, `-VeBekle`: ayni tur icinde soru-cevap.
- Terminalde renkli cikti: yanit ve kimlikler camgobegi, basari yesil, uyari sari, hata kirmizi.
- AgentChef yolu otomatik bulunur (gecerli ayar, yoksa en yeni `~\agentchef*` kurulumu).
- Belgeler: pano yalniz `beyin pano` ile; kart kullanici isteyince acilir; `done` icin hem
  isi yapmayan bir ajanin dogrulamasi hem kullanicinin `onayla TASK-x` satiri.

## 1.2.0 - insan onayi, maliyet, surec oldurme korumasi

**Kirici degisiklikler:**

- **Pano karti artik insan onayi olmadan `done` olmaz.** Kullanici sohbete yalniz
  `onayla TASK-012` satirini yazar (ya da gercek terminalde `beyin pano onayla TASK-012`
  ekrandaki kodu ister). Onay 7 gun gecerli ve tek kullanimlik. Ajan mesaji, oturumlar
  arasi mesaj ve cumle icinde gecen ifade onay SAYILMAZ. Eski davranis:
  `beyin ayar BEYIN_PANO_ONAY kapali`.

**Yeni:**

- `beyin maliyet [gun]`: iki ajanin jeton kullanimi ve API esdegeri maliyet; gun, proje
  ve oturum dokumu, oturum basi sabit yuk, 200K baglami asan oturumlar. Abonelikte gercek
  fatura bu degildir. Gece 04:10'da artimli tarar; her gunluk bloga oturumun toplami yazilir.
- `beyin skill-aday`: tekrar eden yordamsal kavram notlarindan skill adayi listesi
  (`86-compiled/skill-adaylari.md`, Pazar 05:30). Skill'i insan acar.
- **Surec oldurme korumasi (istege bagli):** `kur.ps1 -KillGuard` ile kaydedilir.
  Ajanlari AD ile toptan olduren (`taskkill /IM node.exe`, `Stop-Process -Name claude`...)
  ve baska bir ajan oturumunun PID'ini hedefleyen komutlari reddeder. Codex icin
  `-CodexZorla` + `/hooks` onayi. Zararsiz komuta ~250 ms ekler.
- **Devir blogu:** oturum kapanirken ya da sikistirilmadan once "nerede kaldim / siradaki
  adim" ayni ajanin ayni projedeki bir sonraki acilisinda bir kez gosterilir.
- **Kullanim sonmesi** (`BEYIN_SONME`): 14 gunde 5+ kez baglama gelip hic acilmayan
  kavram notlari siralamada geri duser.
- **Pano brifingi:** kart incelemeye ya da kilide gecince karsi ajana tek bildirim gider.
- **Model limitinde erteleme:** limit mesajindaki sifirlanma saatine kadar ozetleme
  denenmez, butce yakilmaz.
- Doktor: uc durum (OK / SORUN / OLCULEMEDI), kanca yorumlayicisi, auto-memory, yazma
  sondasi, ozetleyici bayraklari (model cagirmadan), maliyet ve kill guard satirlari.

**Duzelen (sessizce yanlis davraniyordu):**

- **Model limiti hatalari "genel hata" sayiliyordu.** Ozetleyicinin arac yasagi listesindeki
  bir ad CLI'da her cagrida uyari basiyordu; uyari stderr'i doldurdugu icin asil limit mesaji
  (stdout) hic okunmuyor, butce iade edilmiyordu. Ozetleyici artik tum araclari `--tools ""`
  ile kapatir ve hata ozeti iki akisi da okur.
- Ajan raporlari ve oturumlar arasi mesajlar kullanici mesaji sanilip kavram enjekte
  ediliyordu.
- Okuma yolundaki bloklarda (devam, aktarim, gunluk) sir maskesi yoktu.
- `kur.ps1 -KuruCalisma` Claude kancalari icin "kuruldu" diyordu (hicbir sey yazilmamisken).

## 1.1.0 - acilis tavani, ajanlar arasi kanal, olcum komutlari

**Duzelen (sessizce yanlis davraniyordu):**

- **Claude Code acilis hafizasi modele ulasmiyordu.** Claude Code kanca baglamini
  10.000 karakterde keser; asan kismi dosyaya atip 2 KB onizleme verir (resmi
  belge). Vault ici acilis 58 KB'ti: model yalniz saglik satirini ve kurallarin
  yarisini goruyordu. Artik toplam tavan `BEYIN_CLAUDE_TAVAN` (9500), kural ve
  guncel-baglam bloklarina karakter tavani, dusen bloklar gorunur bildirilir,
  acilis makbuzu (`beyin makbuz 1 session-start`) boyutu kaydeder.
- **"Ayni kavram bir oturumda bir kez" kurali calismiyordu**: prompt kancasinin
  geri yazimi PowerShell kapsam tuzagi yuzunden diske gitmiyordu; ayni not bes
  kez enjekte ediliyor, yansima notu hic yazilmiyordu.
- Oturum durumu yazimlari kilit altinda; engine.log eszamanli yazimda satir
  dusurmuyor; injection regex'leri zaman asimli; `BEYIN_FLUSH_BUTCE=0` artik tum
  ozetlemeyi durdurmuyor (1-1000'e sikisir); ozetleyici `claude -p` icin arac
  yasagi genisledi (Agent/Skill dahil) ve transkript kalicilig kapali.
- `gom` hata kodunu tasiyor (gece gomme sessizce olmuyor); `doktor` yerli
  `beyin yedek` klasorlerini sayiyor; `niyet -Temizle` silmeyi dogruluyor;
  `canli` bos slotu anlik kapatmiyor; `copcu` bos alani `-Kok` surucusunden
  olcuyor; `derin -SureSiniri` kabul ediyor.

**Yeni komutlar:**

- `beyin aktar` - ajanlar arasi soru/handoff kanali (Codex <-> Claude);
  hedef ajanin acilisinda `[Hafiza: Aktarim]` blogu.
- `beyin bekci` - kaynak bekcisi: commit/RAM, bosta oturumlar, yetim doktor,
  Codex MCP birikimi. YALNIZ gosterir; kapatma komutlarini panoya kopyalar.
- `beyin pano` - AgentChef coordination-board sarmalayicisi (sema v3/v4).
- `beyin kullanim` - enjekte edilen kavram notu sonradan gercekten acildi mi
  ("baglama geldi != kullanildi").
- `beyin geri-getirme-olc` - geri getirme regresyon kapisi: dondurulmus holdout,
  vektor/kelime rank-1; Pazar gece gorevi olarak da kayitli.
- `beyin kirp` - 80-memory'yi kayipsiz arsivler (eski tarihli bolum/satirlar
  `80-memory/arsiv/`); varsayilan kuru, `-Uygula` yazar.

**Degisen davranis:**

- Prompt kancasi sentetik turlarda (alt-ajan raporu, gorev bildirimi, sistem
  hatirlatmasi) arama yapmaz; istemde 2+ ayirt edici terim yoksa konu kapisi
  kapanir ve makbuza ATLANDI / KAPI_KAPALI / ESIK_ALTI yazilir.
- Kelime yolu hafif Turkce ek soyucu kullanir (sorgu ve indeks ayni fonksiyondan
  gecer); kavram satiri `[guncellendi YYYY-MM-DD]` tasir; guncellenen not ayni
  oturumda yeniden basilabilir; Aktif Basliklar'da son 14 gunde tarihli satirlar
  one gelir; current-context 8+ oturum geride kalinca `[Hafiza] UYARI kurator`.
- Sir redaksiyonuna Discord bot, Vercel, Stripe webhook ve Turkce etiket
  ("sifrem:", "parola =", "kurtarma kodu") desenleri eklendi.
- Acilista `[Hafiza] UYARI kaynak:` (commit/RAM) ve ayni klasorde es zamanli
  baska oturum uyarisi; `doktor -Ozet` 20 sn butceli, tek doktor kilidi.
- Laya yerel karar modeli denemesi kaldirildi (gercek vault verisinde sans
  duzeyi); Control koprusu betikleri kaldirildi.

**Kirici degisiklikler:** yok. `laya-makbuz` komutu ve `BEYIN_LAYA_*` ayarlari
kalkti (deneysel, hic duyurulmamisti).

---

## 1.0.0 - ilk kararli genel surum

Motor `2.x` boyunca ic gelistirme surumu olarak yasadi. `1.0.0`, **disaridan
kurulup kullanilmasi amaclanan** ilk surumdur: her komut kendi vaadini tutuyor,
her belge iddiasini kodla karsilastirildi, her yazici yol kum havuzunda
kosturuldu.

> **Surum numarasi geriye gidiyor (`2.4.3` -> `1.0.0`) ve bu bilinclidir.**
> Sayi karsilastirmasi dizge esitligidir, sira degil - yani kurulu bir motor
> guncellemeyi normal bicimde alir. `beyin guncelle` etiketlere ve release'lere
> degil `main` dalindaki `.beyin-version` dosyasina bakar.

### Bu surumde kapatilan davranis hatalari

Hepsi kosarak olculdu. Ortak konulari su: **bir kontrol KENDISI dustugunde
sonucu "hayir" degil "bilinmiyor" saymak**, ve dogrulanmadan "tamam" dememek.

#### Hafiza sessizce yariya dusmustu

- **Icerik-tabanli geri getirme iki gundur hic calismiyordu.** Oturum durumunu
  kilit altinda guncelleyen fonksiyon, PowerShell'in alt kapsam kurali yuzunden
  hicbir sey dondurmuyordu; diske yazim dogruydu, kaybolan yalniz donus
  degeriydi - bu yuzden hicbir hata gorunmedi. Sonuc: yazdigin konuyla ortusen
  eski notlari yuzeye cikaran yol sessizce oldu (makbuz kaniti: gunluk
  `retrieval` satiri 24, 19, 23 iken **0**), protokol hatirlatmasi 15 mesajda
  bir yerine **her** mesajda basildi, her promptta anahtarsiz bir cop durum
  dosyasi yazildi.
- **Ayni oturum durumunda bir yaris daha vardi:** kanca, kilitli artistan sonra
  tum durumu kilitsiz geri yaziyordu; arada gecen surede baska bir promptun
  artisi eziliyordu.

#### Alakasiz notlar enjekte ediliyordu

Geri getirmede kural "hic kelime tutmuyorsa yuksek benzerlik sart, tutuyorsa
dusuk yeter" idi. Yani **tek bir genel kelime** ('eski', 'test') benzerlik
esiginde buyuk bir indirim satin aliyordu ve alakasiz notlar geciyordu
(olculdu: uc gercek istemde gelen alti notun besi boyle gecmisti). Artik
indirim kanitin gucuyle oransal: iki baslik terimi > bir baslik terimi > iki
govde terimi > hicbiri. Ayrica durak listesine icerik tasimayan Turkce
sifat/zarflar ve **bu kasanin kendi gurultusu** ('beyin', 'vault', 'kasa')
eklendi - motorun adi her istemde geciyor, hicbir sey ayirt etmiyor.

#### Gece derlemesi sessizce iptal oluyordu

Model gerektiren gece gorevlerinden once kimlik on kontrolu yapilir; amac
oturum kapaliyken bosuna butce yakmamaktir. Bu kontrol **zaman asimina
ugradiginda da** "kimlik yok" sayiliyor ve gorev atlaniyordu - oturum ACIKKEN.
Artik uc durum var: acik (kosar), gercekten yok (atlar, `KIMLIK_YOK`),
**sonuclanmadi** (yine de dener ve bunu loglar). On kontrol bir tasarruf
onlemidir, bariyer degil.

#### Veri kaybi ve sir sizintisi yollari

- **`beyin sema-goc` okunamayan bir notu KOMSUSUNUN govdesi ve `id`'siyle
  yeniden yazabiliyordu** (okuma `try/catch` disindaydi; dusen okumada degisken
  onceki dongu turundan kalan icerigi tutuyordu). Geri donusu yoktu, ustelik
  cift `id` semayi da bozuyordu.
- **`beyin ice-aktar` sir redaksiyonunun sonucunu okumuyordu.** Motorun en
  buyuk hacimli ve en guvenilmez girdisi icin bir desen duserse maskelenmemis
  metin hem modele hem gunluk loga gidiyordu. Artik fail-closed. Ayni sozlesme
  `beyin niyet` ve geri getirme sorgusunda da kapatildi.

#### "Temiz" ile "bakilamadi" ayni cevap degil

- **`beyin yol-temizle`** okunamayan dosyalari taranmis sayip "temiz" diyordu.
- **`beyin bahcivan`** okunamayan bir kaynak not yuzunden YASAYAN bir kavrami
  arsivleyebiliyordu; ayrica indeks yazimi duserse bos bir `catch` yutup
  "basarili" diyordu - notlar arsive gitmis ama indeks onlari hala listeliyor
  ve o indeks her oturum acilisinda modele veriliyor.
- **`kur.ps1`** ayristirilamayan bir ayar dosyasinda "4 girdi yerinde" + `exit 0`
  diyordu; son dogrulama JSON ayristirmak yerine metin icinde ariyordu ve
  hicbir `HATA` adimi cikis koduna yansimiyordu.
- **`kaldir.ps1`** yazimi dogrulamadan "silindi" diyordu.
- **Doktor kendi hatasini yesil basiyordu:** `brain-cli` cagrisi patladiginda
  satir YESIL ve duzeltme metni bostu; ayni `catch` ikinci bir kontrolu de
  tamamen yutuyordu.
- **Yalniz-Codex bir makinede `beyin derin` duman testi hic kosmuyordu**,
  belgeler "claude yoksa codex'e duser" dedigi halde. Belge dogruydu, kodu tek
  satirlik bir kapi yalanliyordu.

#### Bir kurulumu kaldirmak BASKA bir kurulumu olduruyordu

Zamanlanmis gorevler makine genelindedir. `kaldir.ps1` orada buldugu her gorevi
siliyordu - yani ikinci bir kopyayi (test kurulumu, yedek disk) kaldirmak asil
kurulumun sekiz gece gorevini birden yok ediyordu. Bu, yayin oncesi testte
**canli olarak gerceklesti**. Artik gorevin eylemine bakiliyor.

#### Kucuk ama yanlis sayilar

- `beyin ayar` ile `beyin durum` ayni ayar icin farkli sayi basiyordu (gunluk
  tavan "80" vs "200"): varsayilan iki ayri yerde duruyordu. Ayni sinif iki
  ayarda daha vardi. Artik calisma zamani varsayilanlari **envanterden** gelir.
- **`BEYIN_BRAIN_CLI` ayari hicbir yerde okunmuyordu** - kullanici yazar,
  hicbir sey degisir, hata da almazdi.
- `beyin guncelle`nin "en yeni 3 yedek tutulur" vaadi bir bicim hatasi yuzunden
  olu koddu; her guncelleme motorun tam bir kopyasini birakiyordu.
- `beyin canli` alani hic olmayan eski oturumlar icin "1 kavram" gosteriyordu.

### Degisen komut davranislari

- **`beyin yedek` artik bagimliliksiz.** Eskiden bu depoda **gelmeyen** bir
  harici araca (`brain-cli.mjs`) bagliydi: komut yardimda tanitiliyor, Pazar
  gece gorevi olarak kaydedilmeye calisiliyor ve doktor onu oneriyordu - ama
  motoru yeni kuran biri icin hicbiri calismiyordu. Artik motorun kendi
  PowerShell yedegi var. `TAMAM.txt` tamamlanma isareti tasimayan klasor YARIM
  sayilir ve budamada korunur. `brain-cli` varsa dagitici yine onu tercih eder.
- **`beyin kaldir`** artik dagiticidan erisilebilir (`kur` vardi, `kaldir`
  yoktu).
- **`beyin zamanla -Zorla` ve `beyin copcu -Kok`** artik dagiticidan gecer;
  ikisi de gercek parametreydi ama dagitici tanimadigi icin reddediyordu -
  ustelik `zamanla` kullaniciya tam da `-Zorla`'yi oneriyordu.
- **Rota kendi bayragini iki kez gondermiyor.** `beyin durum -Ozet` gibi
  gereksiz ama makul bir yazim ham bir PowerShell baglama hatasi veriyordu;
  yedi rota etkileniyordu.
- **Gunluk log ozetine `Olculenler` bolumu eklendi:** oturumda gercekten
  olculmus sayilar icin ayri bir yer. "Tahmini degil, yalniz kosarak gorulen."

### Belgeler

- KILAVUZ'da dort komut "Yazar mi? **Evet**" diye listelenmisti; dordu de
  **varsayilan kuru** calisiyor (`-Uygula` sart). Tablo o bayragi hic yazmiyordu.
- `beyin guncelle`nin dokundugu kok dosya listesi `LICENSE` ve `CHANGELOG.md`
  dosyalarini atliyordu - ikisi de korumali degildir, kosulsuz uzerine yazilir.
- Gece gorevi cikis kodu tablosuna iki kod eklendi; "model gerektiren gorevler"
  cumlesinden `derin` cikarildi (zamanlanmis bir gorev degil).
- `CLAUDE.md` ve `AGENTS.md`'de `beyin ice-aktar` **iki dosyada da**,
  `beyin yedek` AGENTS.md'de eksikti.
- **Sozlesme denetcisinin kendisi bayatlamisti:** iki sozlesme dosyasinin esit
  olup olmadigina bakan doktor satiri elle bakimli bir liste kullaniyordu ve
  dokuz komutu kacirmisti. Artik komut adlari dagiticidan **turetiliyor**:
  yeni komut ya iki sozlesmeye de yazilir ya acikca muaf sayilir, sessizce
  kacamaz.
- Bos kasa iskeletindeki `dashboard.md` uc canvas haritasina hic baglanti
  vermiyordu; Obsidian grafik ayarinda iki olu renk grubu vardi.

> **Guncelleyen kullanicilar icin:** `CLAUDE.md` ve `AGENTS.md` korumali
> dosyalardir - yerelde degistirdiysen yeni sozlesme metni **gelmez**.
> Ustune yazmak icin `beyin guncelle -Zorla`.

### Taze kurulumda kalici kirmizi olmasin

Doktorun kendi felsefesi "surekli kirmizi bir satir tum sinyali korlestirir".
Uc satir bu ilkeye uymuyordu: `disk` (sabit 20 GB esigi, onerilen care cogu
zaman silinecek bir sey bulmuyordu), `ajan esligi` (kurulu olmayan ajan icin
kanca bekliyordu), `vault dosya izinleri` (motorun kendi desteklenen caresini
hic yazmiyordu).

---

## 2.x - ic gelistirme surumleri (arsiv)

`2.0` - `2.4.3` arasi surumler bu deponun **ic gelistirme** donemidir. Kisa
sureligine `v2.4.1` - `v2.4.3` etiketleriyle yayinlandilar; `1.0.0` ile
birlikte kaldirildilar. Ozetle o donemde olusan yapi:

- **2.1** - tasinabilirlik: gomulu yollar kalkti, motor baska bir makinede ve
  baska bir vault konumunda tek satir degismeden calisir hale geldi.
- **2.2** - motor iki ajanin ortak mali oldu (`motor/` altina tasindi;
  ozetleyici `claude -p` yoksa `codex exec`). Her kosu **makbuz** birakir;
  `niyet`, `canli`, `bahcivan`, `copcu`, `gom` komutlari ve **gece gorevleri**
  (Gorev Zamanlayici) geldi. Geri getirme `bge-m3` vektor + kelime hibriti oldu.
- **2.3** - kavram notlari **yerinde guncellenir** (yeni malzeme tarihli
  `## Guncelleme` bolumu olarak eklenir, eski govde yeniden yazilmaz);
  `beyin al <yol>` dis kaynagi kavram notuna cevirir; `beyin denetle`
  yakin-ikiz ve celiski tarar; `beyin bagla` her nota makine bakimli
  `## Ilgili notlar` bolumu dokur.
- **2.4** - "baskasi da kurabilsin": `beyin guncelle` tek komutla motoru
  gunceller (notlara dokunmaz), `beyin ayar` tum ayarlari tek yerde gosterir,
  kurulum `beyin` komutunu PATH'e koyar, `kurulum/KILAVUZ.md` yazildi ve yayin
  sizinti tarayicisi yerel proje adlarini da aramaya basladi.

O donemin duzeltmeleri bu dosyada tek tek sayilmiyor; hepsi `1.0.0`'in
davranisina dahildir.
