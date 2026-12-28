# Beyin - Kullanim Kilavuzu

Bu belge, sistemi hic bilmeyen bir Windows kullanicisi icin yazildi. PowerShell
penceresi acabiliyorsan yeterli.

Kanonik bilgi kaynagi kodun kendisidir. Bu kilavuzdaki her komut
`kurulum\beyin.ps1` icindeki dagiticidan, her parametre ilgili betigin `param`
blogundan alindi. Bir seyi burada goremiyorsan `beyin yardim` cikti listesi her
zaman gunceldir.

---

## Icindekiler

1. [Bu nedir, ne degildir](#1-bu-nedir-ne-degildir)
2. [Gereksinimler](#2-gereksinimler)
3. [Kurulum](#3-kurulum)
4. [Gunluk kullanim](#4-gunluk-kullanim)
5. [Komut referansi](#5-komut-referansi)
6. [Vault klasorleri ne ise yarar](#6-vault-klasorleri-ne-ise-yarar)
7. [Ayarlar](#7-ayarlar)
8. [Gece gorevleri](#8-gece-gorevleri)
9. [Sorun giderme](#9-sorun-giderme)
10. [Gizlilik ve guvenlik](#10-gizlilik-ve-guvenlik)
11. [Kaldirma](#11-kaldirma)
12. [Guncelleme](#12-guncelleme)
13. [Takim modu: AgentChef ile birlikte](#13-takim-modu-agentchef-ile-birlikte)

---

## 1. Bu nedir, ne degildir

### Ne yapar

Beyin, **Claude Code ve Codex** icin ortak bir hafiza motorudur. Iki ajan da ayni
Markdown kasasina (vault) yazar; motor iki ajanda da ayni kancalarla kuruludur.

Uc sey kendiliginden olur:

- **Oturum acilisinda** - kurallarin, guncel odagin, acik hatlarin ve *o anda
  calistigin projeye ait* son oturum bloklari ajanin baglamina enjekte edilir.
- **Her promptta** - yazdigin metinle gercekten eslesen kavram notlari
  ozetleriyle yuzeye cikar. Alaka esiginin altinda hicbir sey enjekte edilmez;
  gurultu sessizlikten kotudur.
- **Oturum kapanisinda** - transkript ozetlenir ve o gunun gunluk loguna eklenir.
  Blogun basligina hangi ajan ve hangi proje klasoru oldugu islenir.

Bunlarin ustune gece gorevleri gunluk loglardan **kavram notlari** derler, notlari
birbirine baglar ve notlarin arasindaki yakin-ikiz/celiski ciftlerini tarar.

Sonuc: bir oturumu kapatip yenisini actiginda ajan nerede kaldigini bilir.

### Ne DEGILDIR

- **7/24 calisan bir servis degil.** Motor yalnizca (a) bir ajan oturumu acilip
  kapandiginda ve (b) kaydettiysen gece gorevleri saatinde calisir. Arka planda
  surekli duran bir surec yoktur.
- **Bulut yok.** Notlarin senin diskinde durur. Hicbir sunucuya yuklenmez.
- **Notlarinin uzak yedegi yok.** `beyin yedek` **yerel** bir kopya alir. Baska
  bir diske/bulut klasorune tasimak senin isin. Bu bilincli bir karar (bkz.
  [Gizlilik](#10-gizlilik-ve-guvenlik)).
- **Ucretli bir SaaS degil.** Aboneligi olan tek sey zaten kurulu olan ajan
  CLI'in; ozetleme onun uzerinden yapilir.
- **Bir gorev yoneticisi / veritabani / sir kasasi degil.** Vault kalici bilgi
  icindir; token, parola, baglanti dizesi oraya yazilmaz.

---

## 2. Gereksinimler

| Gereken | Zorunlu mu | Olmazsa ne olur |
| --- | --- | --- |
| **Windows + PowerShell 5.1** | Zorunlu | Hicbir sey calismaz. Motor Windows yol ve kanca varsayimlari uzerine kurulu. PowerShell 5.1 Windows ile hazir gelir, ayrica kurmana gerek yok. |
| **Claude Code CLI ve/veya Codex CLI** | En az biri zorunlu | Kancalar ateslenir, isler kuyruga girer ve **hicbir gunluk log yazilmaz** - kuyruk surekli buyur. Doktor'un `ozetleyici (claude/codex)` satiri bunu soyler. Ikisi birden varsa ikincisi ozetleyicinin yedegidir. |
| **Git** | Istege bagli | Depoyu `git clone` ile almak icin gerekir; ZIP indirip acmak da olur. `copcu` komutu git'in yok saydigi klasorleri olctugu icin git olmadan is bulamaz. |
| **Ollama + `bge-m3` modeli** | Istege bagli | Anlamsal (vektor) geri getirme kapali kalir; motor **anahtar kelime yoluna** duser ve calismaya devam eder. `beyin bagla` (capraz baglantilar) diskteki vektorleri kullandigi icin vektor olmadan is yapamaz. Doktor'un `embedding` satiri hangi yolda oldugunu yazar. |
| **Node.js** (22.12+) | Takim/pano icin zorunlu, gerisi icin istege bagli | `beyin pano`, `beyin takim` ve `beyin bekci` AgentChef'in Node betiklerini calistirir; Node yoksa bu uc komut hata verir. Hafiza motorunun geri kalani Node'suz calisir (`beyin yedek` dahil). |
| **AgentChef** ([github.com/ucsahinn/agentchef](https://github.com/ucsahinn/agentchef)) | Istege bagli | Ortak gorev panosu (`beyin pano`, 1.3.3+) ve takim modu (`beyin takim`, 1.5.0+; herkese acik 1.6.0+) icin gerekir. Yoksa hafiza motoru normal calisir, yalniz bu iki ozellik kapali kalir. Kurulum: asagida **Takim modu: AgentChef ile birlikte**. |
| **Windows Terminal** (`wt.exe`) | Takim panelleri icin | Windows 11'de hazir gelir. Yoksa isciler yine calisir ama Beyin'in kosu/isci panelleri acilamaz; durumu `beyin takim status <runId>` ile izlersin. |
| **Obsidian** | Istege bagli | Notlari duz Markdown olarak zaten okuyabilirsin. Obsidian yalnizca grafik gorunumu, `.base` tablolari ve `.canvas` haritalari icin gerekir. |

> `beyin yedek` bagimliliksizdir: motorun kendi PowerShell yedegini alir.
> `brain-cli.mjs` adli harici arac varsa (bilinen klasorlerde aranir ya da
> `beyin ayar BEYIN_BRAIN_CLI <yol>` ile gosterilir) dagitici **onu** tercih
> eder - zengin bir manifest uretiyor. O arac bu depoda **gelmez**; yoklugu
> yedek almana engel degildir.

---

## 3. Kurulum

### 3.1 Depoyu al

```powershell
cd $env:USERPROFILE\Documents
git clone https://github.com/ucsahinn/dual-agent-brain.git Beyin
cd Beyin
```

Klasor adini ne verirsen vault'un adi o olur. Varsayilan cozum yolu
`%USERPROFILE%\Documents\Beyin` oldugu icin orada `Beyin` adiyla durmasi en az
ayar gerektiren secenektir.

### 3.2 Once kuru calistir (istege bagli ama tavsiye edilir)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File kurulum\kur.ps1 -KuruCalisma
```

Hicbir sey yazmaz, yalnizca ne yapacagini satir satir basar.

### 3.3 Kur

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File kurulum\kur.ps1
```

Kurulum **fikirlidir (idempotent)**: istedigin kadar tekrar calistirabilirsin,
var olan kurulumu bozmaz ve senin icerigini asla ezmez.

Kullanabilecegin parametreler (hepsi `kur.ps1`'in `param` blogunda tanimli):

| Parametre | Ne yapar |
| --- | --- |
| `-KuruCalisma` | Yazmadan once ne yapacagini gosterir. |
| `-Vault "D:\Beyin"` | Vault'u baska bir yere kurar. Goreli yol yazsan bile mutlaklastirilarak kaydedilir. |
| `-YalnizVault` | Yalnizca klasor yapisi + baslangic dosyalari + surum damgasi kurulur. Ev dizinine (launcher, dagitici, kanca ayarlari, skill baglantilari) **hic dokunulmaz**. Ikinci bir vault hazirlamak icin. |
| `-Zamanla` | Gece gorevlerini de kaydeder (bkz. [8. bolum](#8-gece-gorevleri)). Opt-in. |
| `-PathAtla` | `beyin` komutunu PATH'e **eklemez**. Varsayilan aciktir; bkz. [3.7](#37-beyin-komutu-ve-path). |
| `-IzinleriSikilastir` | Vault dosya izinlerini sikilastirir: miras kirilir, tam yetki yalniz sahibi + SYSTEM + Administrators. Opt-in; geri almasi zahmetlidir (`icacls "<vault>" /reset`). |
| `-CodexZorla` | Codex kanca girdilerini beklenen komut+timeout ile yeniden yazar. Codex TUI'de `/hooks` ile yeniden onay **sarttir**. |

### 3.4 Kurulum sonrasi

Kurulumun kendisi bu adimlari `SONRAKI ADIMLAR` basligi altinda ekrana basar:

1. **Codex kullaniyorsan:** Codex TUI'de `/hooks` calistir ve `beyin` girdilerini
   onayla (Trusted olmali). Codex her kanca tanimini hash'ler; **onaylanmamis bir
   kanca sessizce atlanir** - hata vermez, sadece hic calismaz.
2. **Codex oturumlarini `/exit` ile kapat.** Pencereyi kapatmak SessionEnd
   kancasini atesmez. (Claude Code da cokme ve Ctrl+C durumunda atesmez.) Kayip
   olmaz: yetim tarayici 72 saat icinde toplar.
3. **YENI bir terminal ac.** Kurulum `beyin` komutunu PATH'e ekler, ama bir PATH
   degisikligi ancak **yeni acilan** pencerelerde gecerli olur.

### 3.5 Dogrula

Yeni actigin terminalde:

```powershell
beyin durum
```

Komut bulunamazsa (bkz. [9.7](#97-beyin-komutu-bulunamiyor)) tam yol her zaman
calisir:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.beyin\beyin.ps1" durum
```

`beyin durum` agir kontroller icin **20 saniyelik sure butcesi** kullanir
(`-SureSiniri <sn>` ya da `BEYIN_DOKTOR_SURE`; `0` = sinirsiz). Butce dolunca
kalan agir kontroller `ATLANDI` olarak gorunur; `beyin doktor` (tam tarama)
onlari her zaman kosar. Ayni vault icin ikinci bir doktor baslatilirsa
varsayilan 30 sn bekler (`-BeklemeSiniri`), sure dolarsa 3 ile cikar; onu baslatan surec olmusse doktor
kendini kapatir (cikis 4) - boylece arac zaman asimlari yetim doktor birakmaz.

### 3.6 Kurulumdan sonra ne nerede olusur

**Ev dizininde:**

```
%USERPROFILE%\.beyin\
  vault.txt              vault yolunun TEK kaydi
  beyin.ps1              tasinabilir tek giris noktasi (dagitici)
  beyin.cmd              'beyin ...' komut sarmalayicisi (kur.ps1 uretir, elle duzenleme)
  beyin-launcher.ps1     gercek launcher (kancalari kosan dosya)
  ayar.json              ayarlarin kaydi (beyin ayar yazar; ilk kurulumda olusmaz)

%USERPROFILE%\.claude\
  hooks\beyin-launcher.ps1   Codex icin sim; ~\.beyin\ icindeki gercek launcher'a yonlendirir
                             (bu yol DONDURULMUS: Codex kanca tanimlarini hash'ler)
  settings.json              kanca girdileri BIRLESTIRILIR (var olan ayarlarin korunur)
  skills\                    vault'un motor\skills klasorune junction

%USERPROFILE%\.codex\
  hooks.json                 kanca girdileri - yalnizca GEREKTIGINDE dokunulur
  skills\                    vault'un motor\skills klasorune junction

%USERPROFILE%\.agents\
  skills\                    ayni junction (ortak skill deposu)
```

**Kullanici PATH'inde:** `%USERPROFILE%\.beyin` girdisi eklenir - `beyin` komutunu
her yerden calistirabilmen icin. Girdi kayit defterine **`%USERPROFILE%\.beyin`
bicimiyle** ve deger turu korunarak yazilir; boylece profil yolu degisirse girdi
kendiliginden dogru yeri gosterir ve PATH'indeki `%JAVA_HOME%\bin` gibi diger
degisken girdileri donmaz.

**Vault icinde** (yoksa olusturulur, varsa dokunulmaz):

```
<vault>\
  00-inbox\  10-command-center\  20-goals\  30-projects\  40-knowledge\
  50-research\  60-decisions\  70-personal\  80-memory\
  85-daylogs\  86-compiled\  86-compiled\concepts\  86-compiled\sources\
  90-archive\  templates\
  motor\hooks\  motor\scripts\  motor\skills\
  motor\scripts\.state\        (queue, watermarks, sessions, claims, makbuz)
  .beyin-version               motor surum damgasi
  brain.config.json  AGENTS.md  CLAUDE.md
```

`motor\scripts\.state\` motorun calisma durumudur: is kuyrugu, isaretler
(watermark), oturum durumlari, kilitler ve makbuzlar. Elle duzenleme.

### 3.7 `beyin` komutu ve PATH

Kurulum iki sey yapar, boylece bu kilavuzdaki kisa ornekler (`beyin durum`)
gercekten calisir:

1. `%USERPROFILE%\.beyin\beyin.cmd` sarmalayicisini yazar. Bu dosya `cmd`,
   PowerShell ve Git Bash icinden calisir; yaninda duran `beyin.ps1`'i cagirir.
2. `%USERPROFILE%\.beyin` girdisini **kullanici PATH'ine** ekler.

Dolayisiyla:

```powershell
beyin durum
beyin doktor
beyin al "D:\indirilenler\rapor.md" -KuruCalisma
```

**Tek sart: yeni bir terminal.** PATH degisikligi yalnizca yeni acilan
pencerelerde gecerlidir. Kurulumu calistirdigin pencerede komut henuz
bulunmayabilir (kurulum kendi surecinin PATH'ini gunceller, ama acik duran diger
pencereleri degil).

Kurulum PATH'i yazdiktan sonra isletim sistemine bir **ortam degisikligi yayini**
(`WM_SETTINGCHANGE`) gonderir. Bu yayin olmadan Explorer ortam blogunu tazelemez
ve Explorer'dan acilan her yeni terminal yine eski PATH'i miras alir - yani "yeni
terminal ac" tarifi calismazdi. **Yayin basarisiz olursa kurulum bunu soyler** ve
kesin cozumu yazar: oturumu kapatip yeniden ac (ya da tam yolu kullan).

**PATH'e dokunulmasini istemiyorsan:**

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File kurulum\kur.ps1 -PathAtla
```

Bu durumda `beyin.cmd` yine de yerine kurulur (dogrudan tam yoluyla
cagirabilirsin), ama PATH'e girdi eklenmez ve komutlari tam yolla yazarsin:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.beyin\beyin.ps1" durum
```

Bu kilavuzda `beyin <komut>` yazan her yerde, PATH girdisi yoksa yukaridaki uzun
bicimi kullanabilirsin - ikisi ayni seyi calistirir.

PATH yazilamazsa (kisitli kullanici, politika vb.) **kurulum bozulmaz**: adim
`atlandi` olarak raporlanir ve tam yolla her sey calismaya devam eder.

---

## 4. Gunluk kullanim

**Aslinda hicbir sey yapman gerekmiyor.** Ajanla normal sekilde konusursun; motor
oturum acilisinda baglami enjekte eder, kapanista ozeti yazar. Gece gorevlerini
kaydettiysen derleme, gomme ve baglama da kendiliginden olur.

Buna ragmen isine yarayacak dort komut:

```powershell
# Beynim ne durumda? (8-12 satir, model cagirmaz, aga cikmaz)
beyin durum

# Su an ne oluyor: aktif oturumlar, kuyruk, calisan is, butce, niyet
beyin canli

# Ileriye donuk hedefini kaydet (7 gun boyunca iki ajana da enjekte edilir)
beyin niyet "bu hafta kurulumu bitir"

# Motor son 7 gunde ne yazdi, kac bayt, kac butce harcadi
beyin makbuz 7
```

Ipucu: ajanin kendisine de "beynim ne durumda?" diye sorabilirsin - `beyin-doktor`
skill'i iki ajanda da kurulu oldugu icin dogru komutu kendisi calistirir.

---

## 5. Komut referansi

### Oturum gecmisi, raporlar ve durumlar

`beyin gecmis -Proje C:\projem -Is TASK-1 -Json` kalici acilis, devam ve
kapanis zincirini listeler. Motor kendi eklemeli gunlugunu
`motor/scripts/.state/session-history/events.jsonl` altinda tutar; kanal
gunlukleri varsa onlar ve arsivleri de salt okunur birlestirilir. Eski
oturumlar icin olay uydurulmaz.

Kanal hostu, PowerShell kanal ureticisi ve sef MCP ortak gunluk/rapor
katmanina yazar. Dagitici disindaki cagrilar ve arka planda tamamlanan turlar
da kaydedilir. Kalici gecis kimlikleri tekrar yazimi tekillestirir; her
dogrulanmis tur icin tek rapor uretilir. Kayit hatasi `EvidenceError` ile
gorunur; okunur durum komutlari kayit uretmez.

Takimda `plan` sonrasi kosu ve isci klasorlerinde `plan.md` ve `notes.md`
olusur. Var olan notlar korunur; oturum acilisinda yalniz bu dosyalarin
isaretcisi yuklenir. `collect`, mevcut isci raporlarini projenin
`.beyin/raporlar/` kokune aktarip `index.md` uretir. Manuel rapor icin:

```powershell
beyin rapor kaydet -Proje C:\projem -Is TASK-1 -Kaynak C:\projem\sonuc.md
beyin rapor liste -Proje C:\projem -Json
```

Kok disindaki kaynaklar ve baglanti/junction rapor yollari reddedilir.
`rapor liste`, `gecmis` ve `merkez` kayitlari degistirmez. Kanal iscileri
merkezde takim iscileriyle ayni tabloda; rol, proje, son olay, onay sayisi,
gecen sure ve etkin jetonla gorunur. Genel sekmesi kuyrugu ve sprintleri de
ozetler. Sprint bilgisi olmayan kartlar "sprint yok" olarak gosterilir.

Uretici ayni olayi yeniden gonderirken `beyin aktar "bitti" -Kime claude
-Olay TASK-1-completed` kullanabilir: ayni kaynak/isci/olay/durum/hedef tek
kayitta sayilir. Farkli adres veya durum ayri olaydir. Bildirimler mevcut
tur/arac sinirinda bir blokta teslim edilir. Kayit makbuzu `KAYDEDILDI`,
baglam teslimi `GOSTERILDI`, `beyin aktar -Gor <id>` veya yanitla okuma
`OKUNDU`, kapatma `KAPANDI` asamasidir. Goruntuleme okuma sayilmaz.
PowerShell acilis/tur ve JavaScript PreToolUse yollarinin hepsi ayni
JSONL semasinda gosterim makbuzu uretir. Ortak atomik teslim isareti ayni
oturumda farkli yollardan cift gosterimi engeller.

`beyin aktar -Kayit <id> -Durum working` yalniz alicinin durumunu gunceller.
Desteklenen A2A durumlari: submitted, working, input-required, completed,
failed, canceled. Son uc durum terminaldir; gec gelen bildirim kapali isi
yeniden acamaz. Eski acik/tamam kayitlari submitted/completed olarak okunur.

`beyin ipucu-denetle -AgentChef C:\agentchef -Json`, belgelerde ve ekrana
basilan ipuclarinda kullanilan komut/bayraklari kaynak dagitici ve secilen
`team-run.mjs` ile statik karsilastirir. Komut calistirmaz, onay uretmez.
AgentChef koku verilmezse takim bayraklari icin dogrulanamadi uyarisi verir.

Retrieval baslik sinirlarina gore parcali kelime indeksini kullanir.
`beyin geri-getirme-olc -Fusion rrf60 -Json` vektor ve kelime siralarinin
birlesimini ayni dondurulmus holdout ile olcer. Varsayilan hibrittir; RRF
kapalidir. `beyin ayar BEYIN_GETIRME_RRF 1` RRF60'i acar;
`beyin ayar BEYIN_GETIRME_RRF 0` hibrite doner. Tek kosuluk ortam
degiskeni de ayni degerleri kabul eder. Ayar onceligi ortam > dosya > 0.
2026-10-28'de 32 vakada hibrit ve RRF60 rank-1 sonucu ayni: 0,969;
RRF gecikmeyi artirdigi icin varsayilana alinmadi. Yeni bir
degisiklik rank-1'i dusururse o degisiklik varsayilana alinmaz veya geri alinir.

Asagidaki liste `kurulum\beyin.ps1` icindeki `Yaz-Yardim` fonksiyonunun tamamidir.
"Yazar mi?" sutunu **varsayilan** davranisi gosterir.

### 5.1 Tani

| Komut | Ne yapar / ne zaman | Yazar mi? |
| --- | --- | --- |
| `durum` (`ozet`, `status`) | Kisa saglik ozeti. En sik kullanilan komut. Model cagirmaz. Tum kontroller kosar, cikti tabloya degil ozete dokulur. Ayni vault'ta doktor calisiyorsa varsayilan 30 sn bekler; `-BeklemeSiniri <sn>` ile degisir, sure dolarsa cikis 3. | Hayir |
| `doktor` (`doctor`, `tam`) | Tam kontrol tablosu. Bir sey ters gittiginde ilk basvuru. Kontrol sayisi surumle degisir; `TANI` satiri o kosudaki gercek sayiyi basar. Ayni mutex bekleme sozlesmesini kullanir. | Hayir |
| `derin` (`deep`) | Tam kontrol + canli model duman testi (`claude -p`, claude yoksa `codex exec`) + varsa `brain-cli` sema/denetim kontrolu. Bir model arka ucu varsa **gunluk butceden 1 harcar**; hicbiri yoksa duman testi atlanir. | Hayir |
| `makbuz [gun] [betik]` | Motor kosu makbuzlari: ne yazildi, kac bayt, kac butce. Varsayilan 1 gun. `makbuz 7 flush` gibi ikinci parca betik adidir. | Hayir |
| `maliyet [gun]` | Iki ajanin jeton kullanimi ve **API esdegeri** maliyet (2026-10-06): gun, proje ve oturum dokumu; oturum basi sabit yuk (ilk cagrinin baglami); 200K baglami asan oturumlar ("tazelenmeliydi"). Claude transkriptindeki kullanim alanlarini mesaj kimligiyle tekil sayar, Codex'in kumulatif sayacindan fark alir. Artimli: ilk kosu son 35 gunu tarar (birkac dakika), sonrakiler saniyeler. Fiyatlar `motor\scripts\fiyat.json` (tarihli; 90 gunden eskiyse doktor uyarir). Abonelikte gercek fatura bu degildir; Codex/OpenAI icin fiyat girilmedigi icin yalniz jeton gosterilir. Taninmayan satir 'OLCEMEDIM' diye ayri sayilir. Gece 04:10'da `maliyet-tara` gorevi artimli tarar. Flush her gunluk bloga oturumun o anki toplamini tek satir yazar. `-Json`, `-YalnizTara`. | Hayir (`.state\maliyet` haric) |
| `maliyet-tara` | Zamanlayicinin artimli maliyet taramasi icin kanonik kisayol; `maliyet -YalnizTara` ile ayni rotayi kullanir. Normal elle kullanimda `maliyet` tercih edilir. | Yalniz `.state\maliyet` |
| `skill-aday [gun]` | Tekrar eden yordamsal bilgiden **skill adayi** listesi (2026-10-06): son 30 gunde 3+ farkli oturuma ve 2+ farkli gune enjekte edilmis, liste iceren (3+ numarali adim, 4+ madde ya da 'Adimlar' basligi) kavram notlari. Cikti `86-compiled/skill-adaylari.md` (turetilmis). Skill otomatik acilmaz: listeden secip `ai-skill-create` ile taslagi ac. Pazar 05:30 gece gorevi. `-KuruCalisma` yazmaz. | Evet (`86-compiled/skill-adaylari.md`) |
| `kullanim [gun]` | Enjekte edilen kavram notlari kullanici/asistan duz metninde anildi mi? Arac girdisi/ciktisi, reasoning ve sistem metni okunmaz; `acildi` alani eski raporlarla uyum icin korunur, yeni olcum arac kullanimini kanitlamaz. Retrieval makbuzlarini Claude transkriptiyle eslestirir; Codex oturumlari 'transkript yok' sayilir. Varsayilan 7 gun; `-Json`. Rapor `.state/kullanim-son.json`. | Yalniz `.state` ve makbuz |
| `ortak ac|durum|servis` | **Claude-Codex ortak kanal** (1.13.0). `servis`: yerel (127.0.0.1:47616, jetonlu) Codex app-server + dagitici; oturum acilisinda "Beyin Ortak" zamanlanmis gorevi calistirir. `ac [dizin]`: o klasorde servise bagli Codex terminali acar; dizin yazilmazsa bulunulan klasor, kullanici kok klasoru ya da sistem klasorundeyse Beyin kasasi kullanilir (acikca verilen kok/sistem klasoru reddedilir) (masaustu uygulamasi disaridan uyandirilamaz). `-Kime codex -Proje <klasor>` acik aktarimi o klasordeki ortak Codex'te kendiliginden tur acar; Codex `-Yanit <id>` ile doner, Claude oturumu Stop kancasi (`ortak.mjs claude-bekle`, asyncRewake) ile uyanir. Koruma: her aktarim bir kez, saatte en cok 12 (`BEYIN_ORTAK_TAVAN`), from=codex Codex'e donmez, servis oncesi birikim tasinmaz; commit/push/yayin/silme/kurulum icin aktarim onay sayilmaz. Durum: `~/.beyin/ortak/` (token yalniz kullanicida). 1.14.0: hedefsiz aktarim yalniz gonderenin projesindeki Claude oturumunu uyandirir; `ac` sistem klasoru, kullanici koku ve surucu kokunde reddeder; Codex `-m gpt-6-luna` orta eforla acilir (`BEYIN_ORTAK_MODEL`/`BEYIN_ORTAK_EFOR`, `-` bayragi kaldirir). 1.16.1: `ac` kapali servisi kendisi baslatir ve Codex'i verilen proje klasorunde acar; servis penceresiz calisir (`ortak kur`). | Yalniz `~/.beyin/ortak` |
| `gemini <alt>` (`agy`) | **Gemini ile medya okuma** (1.12.0). Antigravity CLI (`agy`) ve kulak-goz skill'i uzerinden video, ses, gorsel ve PDF okutur. `kontrol` (kota, harcamaz), `istekler`, `izle <video> [--istek ...]`, `dinle <ses>`, `sor <dosya> "soru"` (gorsel/PDF dogrudan agy, ses/mp4 kulak-goz), `md <pdf|gorsel|ses> [-Cikti x.md]` (Ozet/Kararlar/Yapilacaklar/Sayilar/Acik sorular notu, sirlar maskeli; sonra `beyin al x.md`), `kare <video> <an>` (yerel, gonderim yok). **Gizlilik kapisi:** kasa, `.ssh/.claude/.codex/.agents/.beyin/.aws/.config` ve sir adli dosyalar asla gonderilmez (cikis 3); izinli klasor (`Desktop\yt`, ek: `BEYIN_GEMINI_IZINLI`) disi dosya `-Onay` ister (cikis 4). Kuyruk/yeniden deneme/arka plan yok (Antigravity kosullari). Her bulgu iddiadir: `kare` ile dogrula. Makbuz: `gemini`. Kota bitti: cikis 2. | yok (md: kasa disi dosya) |
| `ruya [-Proje <ad>]` | **Onayli hafiza bakimi** (1.11.0). Argumansiz: projeleri listeler (dokum okumaz). `-Proje <ad>`: o projenin son kostan beri (ilk kosu 7 gun, `-Gun`) acilan Claude + Codex oturumlarindan kullanici/asistan metnini, sirlar maskeli ve model cagirmadan, gecici klasore ozetler; `00-inbox/ruya/<tarih>-<proje>.md` inceleme notunu acar. Analizi `ruya` skill'i yapar: kural adayi (en az iki oturum), eskiyen bilgi, birlestirme, kayda gecmemis karar, baglanti, unutulmus acik is. Kabul edilmeyen hicbir not degismez. `-Kapat <kosu>` izi (`.state\ruya\<proje>.json`) ilerletir ve yalniz o kosunun gecici dosyalarini siler; `-Temizle <kosu>` vazgecer (iz ilerlemez). 300 bin karakter ustu ozet `buyuk: true` doner: devam etmeden sor. `-Json`. | `00-inbox/ruya` (yalniz not) |
| `geribildirim <not> yanlis|eskimis|dogru` | Kavram notunu isaretler (1.14.0); yanlis/eskimis notlar geri getirmede geri duser. `-Liste` isaretlileri gosterir. | Yalniz `.state` |
| `geri-getirme-olc` | Geri getirme regresyon kapisi: kavram notlarindan uretilen sorgularla vektor (bge-m3) ve kelime yolunun rank-1 / ilk-2 / bos donus oranlari. `-Dondur` fixture'i (`motor/scripts/fixtures/geri-getirme-holdout.json`, SHA-256'li) yeniden uretir - bilerek yapilir; `-Esik 0.8` altinda cikis 5. Doktor tam taramada son sonucu gosterir. | Yalniz `.state` ve -Dondur ile fixture |
| `ara "sorgu"` | Hafizada istek uzerine arama: kavram notlari, aktarim gecmisi ve gunluk bloklari. Once kisa indeks sonucu, `-Id <slug|aktarim-id>` ile secilen kaydin tam metni. `-Bolum kavram|aktarim|gunluk`, `-EnFazla 1-50`, `-Json`. Salt okunur; yeni indeks veya makbuz yazmaz. | Hayir |
| `motor/scripts/test-motor.ps1 -Degisen` | Yalniz degisen motor/kurulum dosyalarina eslesen Pester/Node testlerini calistirir; secim ve gerekceyi yazar. Kapsamli degisiklikte tam kapida kalir. | Hayir |
| `motor/scripts/test-motor.ps1 -AtlaKanitliysa` | Tam Pester basarisindan uretilen agac/Pester/PowerShell kaniti eslesirse calistirmadan dogrulanmis tarihini yazar. Varsayilan davranis tam testtir. | Yalniz test kaniti |
| `pano tara` | Suresi gecen kira, uzun sure review ve etkinliksiz in_progress kartlarini salt okunur raporlar; onerilen sonraki komutlari gosterir. | Hayir |
| `codex gonder|ac -Kart TASK-x` | Worker kaydina pano karti baglar. | Kanal kaydi |
| `canli [dk]` | Su an ne oluyor: aktif oturumlar, kuyruk, calisan is, butce, niyet. Varsayilan pencere 30 dakika. | Hayir |
| `merkez [-Sekme]` | **Tum sistemin canli izleme ekrani** (1.4.0; 1.5.0 sekmeli): liderler (Claude/Codex oturumlari), takim kosulari ve iscileri, onay bekleyen satirlar, pano, aktarimlar, kaynak, maliyet, bugun/dun ve teshis. Dort sekme (Genel, Ajanlar, Kosular, Olaylar), ajan ayrintisi, `c` ile secili satirin komutunu panoya kopyalama; 1.6.0: `?` yardim, `f` filtre, `g` ilk soruna atla, istege bagli ses (`BEYIN_MERKEZ_SES`, `BEYIN_MERKEZ_SESSIZ`). `-Sekme` yeni Windows Terminal sekmesinde acar. Ayrinti: 13.4. | Hayir |

Paralel isci sayisinin tek kaynagi `beyin kapasite` (`.state/kapasite.json`) onerisidir; sabit sayi yoktur, tavan 8. Paralel is yalniz bagimsiz isler ya da ayri dogrulama varsa acilir.

```powershell
beyin durum
beyin doktor
beyin makbuz 7
beyin canli 60
```

Temsili `durum` ciktisi (gercek degerler senin makinende farkli olur):

```
BEYIN DURUMU  (2026-01-15 09:12)  ·  motor v1.0.0
  Saglik      : temiz (NN kontrol)
  Butce       : 3 / 200 flush tavani (derleyici rezervi 210)
  Is kuyrugu  : 0 bekleyen flush isi · derleme: 1 gun bekliyor
  Makine      : 41 gunluk log · 26 kavram notu
  ...
  Embedding   : 26 vektor / diskte 26 kavram (bge-m3, 1024-d, 0 gun once)
  Motor surumu: guncel: 1.0.0 (uzak kontrol 5 saat once)
  Ayarlar     : yok - tum ayarlar varsayilan (normal)
```

### 5.2 Bakim

| Komut | Ne yapar / ne zaman | Yazar mi? |
| --- | --- | --- |
| `pano <komut>` | Ortak gorev panosu: AgentChef `coordination-board.mjs` (sema v3/v4: sahip, yazma kapsami, kira, brief, kanit; 1.3.3 ile `blocked`/`cancelled` durumlari, `assign`, `resolve-handoff`, `handoff-check`, `show --status open --owner x`, done icin `--verified-by` sahipten farkli biri, geri hareketlerde `--reason`) icin sarmalayici. Tek ortak state `motor\scripts\.state\board.json`; komut ve `--bayraklar` AgentChef'inkiyle birebir, `--state` ve `--json` otomatik eklenir. Komutlar: `init`, `create --id TASK-012 --title ... [--owner-agent codex --owner-session x] [--write-repo Beyin --write-paths a,b]` (koordinator zorunlu: `--owner-coordinator` verilmezse `-Koordinator qa` ya da ayar `BEYIN_PANO_KOORDINATOR`, varsayilan `leadership_coordinator`), `brief --task id --brief-file brief.md` (7 alan: Hedef, Kanit, Yazma kapsami, Sinirlar, Bitti kriteri, Donus bicimi, Kullanicinin ozgun cumlesi), `brief-check --brief-file ...`, `renew-lease --task id --minutes 90`, `transition --task id --status in_progress` (brief + canli kira yoksa reddedilir), `add-evidence`, `handoff`, `attach-report`, `show`. Her degisiklikte `10-command-center\pano.md` yeniden yazilir; oturum acilisinda isletim satirina `Pano: N acik, M bu projede (...)` ve bu repoya yazan acik kartlar icin `[Hafiza] UYARI pano:` satiri eklenir (node baslatilmaz). Ayar: `BEYIN_AGENTCHEF_KOK`. |
| `takim <komut>` | **Takim kosusu** (2026-10-12; AgentChef 1.5.0+ `scripts/team-run.mjs` gerekir): sef = kullanicinin konustugu Claude oturumu, isciler = Codex (`codex exec`, abonelik); isci sayisi sabit 4 degil, `beyin kapasite` onerisini izler (bos RAM + commit esigi, tavan 8; AgentChef `maxWorkers` bu sayiyi `.state\kapasite.json`'dan okur), her isci kendi git worktree'sinde (`takim/<runId>-<TASK>` dali), kendi pano kartiyla, gorunur Windows Terminal sekmesinde. Komut ve `--bayraklar` motorla birebir, `--state` (board.json) ve `--json` otomatik: `plan --repo <yol> --plan-file <plan.json>` (kartlari acar, kosu `planned`), `start --run <id>`, `status`, `collect` (isci ciktisi + gercek mutasyon -> kart `review`), `integrate` (ara dal `takim/<runId>`, checks), `verify` (salt-okunur `test_verifier` iscisi), `merge --run <id>` (ara dal senin daline), `pause`, `resume`, `abort`, `cleanup`, `doctor`. Beyin fiilleri: `durum [id]`, `baslat <id>` / `birlestir <id>` (etkilesimli terminal onayi), `durdur <id>` (= abort; isci surecleri yalniz motor durdurur, taskkill ASLA), `maliyet <id>` (kart basina jeton). **Iki insan onayi** sohbete tek satir: `baslat <runId>` (`start` oncesi) ve `birlestir <runId>` (`merge` oncesi); `onayla TASK-x` kurallari aynen (gercek kullanici satiri, 7 gun, tek kullanimlik; ajan mesaji, sentetik tur ve isci oturumu saymaz; onaysiz exit 5, node cagrilmaz). Kosu kaydi `motor\scripts\.state\team-runs\<runId>.json` (motor yazar), onay `.state\approvals\<runId>.baslat|birlestir.json` (motor okur, uretmez). Isci oturumu acilista `[Hafiza: Takim]` blogu alir (vault baglami yuklenmez, toparlama atlanir), kapanista sefe tek "isci bitti" brifingi yazar; `beyin aktar "..." -Isci TASK-x` yalniz o isciye gider. Turetilmis gorunum `10-command-center\takim.md`; doktor `takim` satiri; bekci iscileri kosu/kart ile listeler. Push/PR ve kart `done` (`onayla TASK-x`) ayri adimlardir. | `.state` (kosu, onay, takim.md) **Isci paneli (1.3.1, v15; kosu panosunda [d] butunlestirme ayrintisi):** `start` basarili olunca her isci icin premium panel (stat kartlari: sure, jeton, komut, dosya, test, son olay; kosu panosunda asama ilerleme cubugu + isci/jeton/sure/kontrol/dogrulama/dosya kartlari) (`motor/scripts/takim-izle.ps1`; motor kaydi + `events.jsonl`, yalniz okur) Windows Terminal sekmesinde acilir, motorun ham `watch` sekmesi kapatilir; `izle <id> [TASK ...|pano]` panelleri yeniden acar (`pano` = yalniz kosu panosu: tum isciler, asama cizgisi, SIRADA komutu); ayar `BEYIN_TAKIM_PANEL` `on` (varsayilan) / `motor` / `off`. Acilista acik kosu yoksa sef `Takim modu hazir` ipucunu gorur (1.3.1). AgentChef 1.6.0+ ile takim modu herkese aciktir (bayrak gerekmez); kapatmak icin `AGENTCHEF_TEAM_MODE=off`. 1.5.x motorlarda sarmalayici deneysel bayragi kendi surecinde verir; ortamdaki farkli degere dokunmaz. |
| `kota [-Esik 80] [-Json]` | **Kota kapisi** (G06, 2026-12-10): yonlendirmeden once Claude kotasini (`motor\scripts\.state\kota.json`, merkez kota karti yazar; 6 saatten eskiyse `ESKI OLCUM`) ve en yeni Codex rollout'undaki `rate_limits` yuzdesini okur. Codex >= esik ise `oneri: claude` (is Claude alan uzmanina, ADR-013); Claude da >= %90 ise `bekle`. Sifirlanma zamani gecmis pencere 0 sayilir. Salt okur, ag cagrisi yok. | - |
| `kapasite [-Json]` | (Sikistirma sonrasi acilis `kapasite.json` dosyasini yenilemez; oturum acilisi yeniler.) **Canli es zamanli ajan onerisi** (2026-10-19): bos RAM ve commit esiginden tek formulle (commit esigi asildiysa ya da bos RAM 4 GB altindaysa 0, aksi halde (bos RAM - 2 GB) / 1,5 GB, tavan 8). `beyin merkez` kartindaki "N ajana yer var", `beyin bekci` ve AgentChef takim kosusu ayni sayiyi kullanir. Her kaynak olcumu `motor\scripts\.state\kapasite.json` dosyasini tazeler: `{"v":1,"ts","onerilen","tavan","bosRamGB","commitYuzde","neden"}`. Salt olcer, hicbir sureci kapatmaz. |
| `bekci` | Kaynak bekcisi (tam katman). Commit/RAM yuzdesi, son 14 gunun oturum dosyalari (ajan, proje, kac dakikadir sessiz, Herdr pane), ebeveyni olmus yetim `doktor.ps1` surecleri, Codex MCP birikimi (AgentChef `codex-process-hygiene.mjs --json`; `BEYIN_AGENTCHEF_KOK` altinda once `plugins\agentchef`, sonra `plugins\agentchef-workflows`; ikisi de yoksa ATLANDI) ve yalniz-rapor disk ozeti (Claude transkriptleri, Codex oturumlari, Codex sqlite). **Hicbir sureci kapatmaz**: `taskkill ... /T /F` ve `herdr pane close <pane>` satirlarini panoya kopyalar, karar sende. `-BostaDk n`, `-Json`, `-PanoyaKopyalama` (panoya yazma). Oturum acilisindaki tek satirlik uyari (`[Hafiza] UYARI kaynak:`) ucuz katmandir: esikler `BEYIN_BEKCI_COMMIT` (vars. 95) ve `BEYIN_BEKCI_BOSTA_DK` (vars. 120). |
| `geri-getirme-olc` deney bayraklari | `-Fusion hibrit|rrf5|rrf60`, `-TopK N`, `-SonmeYok` (2026-10-06): varsayilan disi her ayar DENEY sayilir; rapor `.state\geri-getirme-deney.json`, makbuz `OLC_DENEY` (haftalik kapiyi kirletmez). 2026-10-06 olcumu: RRF iyilestirme getirmedi (sonmeyle 0,844, sonmesiz 0,969); varsayilan hibrit kaldi. | Hayir |
| Devir blogu | Flush ozetinin son bolumu `**Devir:**` (nerede kalindi / siradaki adim / dokunulmayacak dosya). Sikistirma oncesi ve oturum sonu flush'inda aktarim olarak kaydedilir (`kind=devir`); ayni ajanin AYNI projedeki bir sonraki acilisinda bir kez gosterilir ve kapanir; oturum icinde gosterilmez. Ayni oturumun yeni devri eskisini kapatir. | Aktarim kaydi |
| `pano onayla TASK-x` | **Insan onayi** (2026-10-06): pano kartini `done` yapmak icin gerekir (ayar `BEYIN_PANO_ONAY`, varsayilan `zorunlu`). Iki kanal: (1) sohbete **yalniz onay komutundan olusan bir satir** yaz: `onayla TASK-012` (birden fazla: `onayla TASK-012, TASK-013`); cumle icinde gecen ifade ya da ajan/oturumlar arasi mesaj sayilmaz; (2) etkilesimli terminalde `beyin pano onayla TASK-012` ekrandaki kodu ister (ajan kabugu etkilesimsiz oldugu icin orada reddedilir). Onay 7 gun gecerli ve tek kullanimlik; kayit `motor\scripts\.state\approvals\`. Ayrica pano karti `review` ya da `blocked` durumuna gecince karsi ajana (koordinatore) tek bir **brifing** aktarimi yazilir; kart ilerleyince brifing kendiliginden kapanir. | `.state` (onay kaydi) |
| `aktar [metin]` | Ajanlar arasi aktarim kanali (Codex -> Claude ve tersi). **Teslim (2026-10-07):** hedef ajan calisiyorsa bir sonraki Bash/PowerShell cagrisinda modele eklenir (kill guard on filtresi, PreToolUse baglami; yeni kanca gerekmez), degilse bir sonraki mesajinda ya da acilista; gonderen `-Hedef <proje>` vermedikce her proje klasorunde (eskiden yalniz gonderenin proje adiyla ayni klasorde gorunuyordu). `-Yanit <id>` soruya yanit yazar ve soruyu kapatir; `-Bekle <id> [-Sure 100]` yaniti kendi turunda bekler; `-VeBekle` gonderip bekler. Aktarim KALICI kayittir; teslimi hedefin bir sonraki aracina/mesajina baglidir, ANLIK degildir. Bosta duran bir **Claude** oturumunu uyandiran canli kanal Claude Code'un oturumlar arasi mesajidir (SendMessage / ListAgents): Claude-Claude konusmasi oradan yurur, karar ve devir ayrica `aktar` ile kayda gecer. Bosta duran Codex oturumunu yalniz `beyin ortak ac` ile acilmis terminal alir (bkz. `ortak`). **`beyin aktar dinle -Kime claude [-Proje x]`** (2026-10-19): Claude Code'un Monitor araciyla arka planda baslatilir; yeni ve bu ajana/projeye adresli acik aktarim dustugu anda TEK SATIR basar (kimlik, gonderen, temizlenmis 140 karakterlik onizleme; tam metni ASLA basmaz) ve bosta oturum o satirla uyanir. FileSystemWatcher kullanir, yoklama yok; bosta jeton maliyeti 0. Monitor en cok 30 dk acik kalir, suresi dolunca yeniden kurulur; Claude oturumu acilista bunu onerir. Bir mesaj bir oturumda TEK KEZ gosterilir (acilis, mesaj kancasi ve calisirken teslim ayni atomik isaret deposunu kullanir: `.state\handoff-teslim\<oturum>\`); alt ajan cagrilarina teslim edilmez. Yanit yalniz acik ve sana yazilmis soruya verilir. Ekran: terminalde yanit/kimlik camgobegi, basari yesil, uyari sari, hata kirmizi; cikti bir ajana yonlendirildiginde duz UTF-8 metin. `-Tur devir` ile "nerede kaldim / siradaki adim" devri (yalniz ayni ajana); yeni aktarim hedef ajana oturum ICINDE de (bir sonraki mesajinda) bir kez gosterilir. `beyin aktar "soru" -Kime claude` kaydi `motor\scripts\.state\handoff\` altina yazar; hedef ajanin her YENI oturumunda `[Hafiza: Aktarim | N acik]` blogu olarak gorunur (ayni oturumda ikinci acilis tekrar gostermez; vault disinda yalniz o projeye ait olanlar). Istege bagli `-Kanit`, `-Kapsam`, `-Risk`, `-Sonraki`, `-Elenen` (denenip birakilan yol + neden), `-Yarim` (yarim kalan degisiklik), `-Proje`; git surumu kendiliginden eklenir. Metin 2400, diger alanlar 1200 karaktere kadar saklanir. **Isciye adresli (sema v3, 2026-10-12):** `-Isci TASK-x` yalniz o takim iscisine (Codex) gider, genel `-Kime codex` mesaji iscilere dusmez; isciden gelen mesaj listede ve bloklarda `codex/TASK-x` etiketlidir; `-Oturum <anahtar>` belirli bir oturuma. Argumansiz: acik liste (`-Hepsi` kapananlar dahil). `-Tamam <id>` kapatir; kapali kayitlar 7 gun sonra `handoff\arsiv`e tasinir. Turetilmis gorunum `10-command-center\aktarimlar.md` her degisiklikte yeniden yazilir. Metinler sir redaksiyonundan gecer (fail-closed). |
| `kirp [-Gun 30] [-Uygula]` | 80-memory'yi KAYIPSIZ kisaltir: `current-context.md`'de tarihi -Gun'den eski `## YYYY-MM-DD` bolumleri ve `active-threads.md`'de son tarihi eski satirlar `80-memory/arsiv/` altina tasinir (en yeni ustte). Tarihsiz bolum/satira dokunmaz. **Varsayilan KURU**: plan basar, hicbir sey yazmaz; `-Uygula` yazar. Neden: Claude Code kanca baglamini 10.000 karakterde kesiyor; buyuyen dosyalar acilista modele ulasmiyordu. | Yalniz `-Uygula` ile (kuratorlu bolge) |
| `niyet [metin]` | Ileriye donuk hedefi kaydeder; 7 gun boyunca oturum acilisinda iki ajana enjekte edilir. Argumansiz cagrilirsa kayitli niyeti gosterir. `-Proje x` ile projeye baglar, `-Temizle` siler. | **Evet** (durum dosyasi) |
| `topla [gun]` | Pencereden dusmus (yetim) oturumlari toplar. **Varsayilan kuru calisma, 3 gun.** | Hayir (kuru) |
| `topla-uygula` | Ayni, ama gercekten isler. Model cagirir. | **Evet** |
| `derle` (`compile`) | Gunluk loglardan kavram notu uretir. Model cagirir. | **Evet** |
| `derle-zorla` | Bekleyen gunleri zorla derler (`-Force`). | **Evet** |
| `al <yol>` (`kaynak`, `ingest`) | Dis kaynagi (makale/rapor/dokuman) okur ve kavram notuna cevirir. Desteklenen: `.md .markdown .txt .log .html .htm .json .csv`. Kaynak sayfasi `86-compiled\sources\` altina duser. `-KuruCalisma`, `-Proje x`, `-Json`, `-MaxKavram 3`. | **Evet** (`-KuruCalisma` yoksa) |
| `denetle` (`lint`) | Kavram notlari arasinda yakin-ikiz / celiski taramasi (semantik lint). Hizli yol diskteki vektorleri kullanir, model cagirmaz ve butce harcamaz. `-MinCos` (varsayilan 0.80), `-EnFazla` (25), `-Json`. `-Derin` tek model cagrisiyla hakemlik yaptirir ve **1 butce harcar**. | Hayir (rapor) |
| `arsivle` (`archive`) | Eski gunluk loglari `90-archive`'a tasir (varsayilan 90 gunden eski). **Varsayilan kuru**; yazmasi icin `-Uygula`. | Hayir (kuru) |
| `bahcivan [gun]` (`gardener`) | Kavram/skill/betik kullanim raporu: canli, uyuyor, olu-aday. Varsayilan pencere 90 gun. **Kuru rapor.** | Hayir (kuru) |
| `bahcivan-uygula` | Olu aday kavramlari `90-archive`'a tasir. Makbuz kapsami dolmadan (90 gun) hicbir seyi olu saymaz. | **Evet** (tasir, silmez) |
| `copcu` (`janitor`) | Disk copcusu: repolardaki git'in yok saydigi cikti klasorlerini olcer. Varsayilan koklar `Desktop` ve `Documents`; `-Kok <dizin>` ile degistirilir, `-MinMB` (50) esigi. **Kuru rapor.** | Hayir (kuru) |
| `copcu-uygula` | **DIKKAT: KALICI SILER.** Kapilardan gecen klasorleri diskten kaldirir. `-CopKutusu` verirsen geri donusum kutusuna atar. | **Evet - KALICI** |
| `gom` (`embed`) | Kavram notlarini `bge-m3` ile gomer (vektor geri getirme). Ollama gerekir. `-Zorla` ile tumunu yeniden gomer. | **Evet** (vektor indeksi) |
| `bagla` (`link`) | Her kavram notuna en yakin kardeslerini gosteren `## Ilgili notlar` bolumunu hesaplar. Once `gom` calismis olmali. **Kuru.** | Hayir (kuru) |
| `bagla-uygula` | Ayni, ama bolumleri gercekten yazar. `-MinCos` (0.55), `-EnFazla` (4), `-Json`. | **Evet** |
| `zamanla` (`schedule`) | Gece gorevlerini Windows Gorev Zamanlayici'ya kaydeder. `-Liste`, `-Kaldir`, `-KuruCalisma`. | **Evet** (zamanlanmis gorev) |
| `zamanli <komut>` | Zamanlayici sarmalayicisi: kimlik on kontrolu + `[zamanlayici]` logu + makbuz. Elle cagirman gerekmez; gorevler bunu kullanir. | Komuta gore |
| `telafi` (`motor/scripts/telafi.ps1`) | Kacirilan gece zinciri (derle, gom, bagla, topla, copcu, maliyet): son BASARILI derleme 26 saatten eskiyse bir kez, kilitli kosar; derle duserse `TELAFI_HATA` (sonraki acilista yeniden dener), adimlar arasinda gece gorevi baslarsa kalanlari birakir. Varsayilan kuru plan; `-Uygula` kosar, `-EsikSaat`, `-Json`. `beyin zamanla` bunu `beyin-telafi` gorevi olarak oturum/kilit acilisina baglar (1.10.8). | `-Uygula` ile **Evet** |
| `konsolide` (`motor/scripts/konsolide.ps1`) | Kavram konsolidasyonu (1.10.8): cok `## Guncelleme`li notlari katlar, son denetim raporundaki yakin ciftleri birlestirir (B arsive, index.md girdisi ve A'daki B baglantilari temizlenir), 90 gun kullanilmayanlari arsive tasir (bahcivan olcumu, yalniz `-Uygula`'da). Varsayilan kuru; `-Uygula` en fazla `-EnFazla 5` model cagrisi yapar, model sirasinda degisen notu atlar, orijinaller `90-archive/86-compiled/konsolide/<gun>/`. `-Is katla|birlestir|emekli|hepsi`, `-Json`. Silmez. | `-Uygula` ile **Evet** (model + tasir) |
| `motor/scripts/gece-olc.ps1` | `gom` gece basariyla bitince zamanli-kos tarafindan cagrilir: holdout olcumu, rank-1 gerilemesinde `geri-getirme-gerileme.json` + engine.log uyarisi (doktor gosterir). Olculemeyen gece onceki gerilemeyi korur; olcum 600 sn'de biterse sonlandirilir. `BEYIN_GECE_OLC=0` kapatir. | Yalniz `.state` |
| `yedek` (`backup`) | Tam vault yedegi alir -> `.brain/backups/beyin-<damga>/`. **Gercekten yazar**; plani gormek icin `-KuruCalisma`, kac yedek tutulacagi icin `-Tut <n>` (5). Kopyaya girmeyenler: `.git`, `.obsidian`, `*/.state`, yedek klasorunun kendisi. Tamamlanma isareti `TAMAM.txt` tasimayan klasor **yarim** sayilir. brain-cli kuruluysa o tercih edilir (`backup-<damga>/`, `manifest.json`'li); basarisiz olursa motorun kendi yedegine duser, basarili olursa ayni `-Tut` siniriyla en yeni tam `backup-*` yedekleri tutulur, `manifest.json`'siz (yarim) klasorlere dokunulmaz. | **Evet** |

> **`copcu-uygula` hakkinda.** Silmeden once yedi kapinin **hepsi** birden
> saglanmak zorundadir: klasor git'te yok sayilan/izlenmeyen olacak, adi izin
> listesinde olacak (`frames`, `output`, `.cache`, `.next-*` gibi; `.next` ve
> `node_modules` **asla**), 24 saatten eski olacak, yasak koklerin (vault,
> `~\.claude`, `~\.codex`, `~\.beyin`, `~\.agents`) disinda olacak, junction/symlink
> olmayacak, bir git reposunun altinda ve o repoda izlenen dosya icermeyecek,
> boyutu `-MinMB` esigini gececek. Izlenen (commit'lenmis) hicbir dosyaya
> dokunmaz. Yine de once `copcu` ile raporu oku, sonra uygula.

```powershell
beyin niyet "bu hafta kurulum belgesini bitir"
beyin topla 7                 # kuru: ne yapacagini gosterir
beyin topla-uygula 7          # gercekten isler
beyin al "D:\indirilenler\rapor.md" -KuruCalisma
beyin denetle
beyin copcu -MinMB 10         # once rapor
beyin bagla                   # once kuru bak
beyin bagla-uygula            # sonra yaz
```

### 5.3 Ayarlar

| Komut | Ne yapar / ne zaman | Yazar mi? |
| --- | --- | --- |
| `ayar` (`ayarlar`, `config`, `settings`) | Argumansiz: tum ayarlari etkin degeri ve **kaynagiyla** listeler. `ayar <ad>` tek ayarin detayini gosterir. `-Liste`, `-Json`. | Hayir |
| `ayar <ad> <deger>` | Ayari kalici yazar (`%USERPROFILE%\.beyin\ayar.json`). `BEYIN_` oneki ve buyuk/kucuk harf serbest. Yazimdan sonra **geri okuyup dogrular**: dosya kilitliyse basari mesaji basmaz, `AYAR_YAZILAMADI` makbuzu birakir ve sifir-disi cikar. | **Evet** |
| `ayar <ad> -Sil` | Ayari dosyadan kaldirir, varsayilana dondurur. Silme de geri okunarak dogrulanir. | **Evet** |
| `ayar BEYIN_VAULT <yol>` | Vault yolunu degistirir. Once `<yol>\motor\hooks\lib.ps1` **motor imzasini** arar; yoksa reddeder (`-Zorla` ile asilir). Yazarken `vault.txt.onceki` yedegi birakir ve geri donus komutunu ekrana yazar. | **Evet** (`vault.txt`) |

Ayrinti icin bkz. [7. bolum](#7-ayarlar).

### 5.4 Tasima / kurulum

| Komut | Ne yapar | Yazar mi? |
| --- | --- | --- |
| `guncelle` (`update`) | Motoru GitHub deposundan tazeler ve ardindan `kur.ps1` + `doktor` kosar. **Notlara dokunmaz.** `-KuruCalisma`, `-Zorla`, `-GeriAl`, `-Json`, `-Depo`, `-Dal`, `-Kaynak <klasor>` (yerel paket). AGENTS.md, CLAUDE.md, brain.config.json ve templates/ dosyalari onceki kurulum manifestiyle ayniysa yenilenir. Yerel duzenlemeler, kayitli silmeler ve tabani bilinmeyen mevcut dosyalar korunur. Diger yonetilen dosyalarda yerel degisiklik cakismaya yol acarsa guncelleme yazmadan durur (cikis 3, `GUNCELLE_CAKISMA`). `-Zorla` yedekleyip ezer. `-Json` her zaman `cakismalar` tasir. | **Evet** (yalniz motor yuzeyi) |
| `kur` (`install`) | Kurulumu yeniden calistirir. `kur.ps1`'in tum parametrelerini kabul eder. | **Evet** |
| `yayinla` (`publish`) | Motoru + kurulumu bir GitHub deposuna gonderir. **Notlari gondermez** (izin listesi + sizinti taramasi). Varsayilan kuru; `-Uygula`, `-Gonder`. | Kuru (varsayilan) **Paket (1.11.0):** her yayin `<hedef>-paket\beyin-motor-<surum>.zip` + `.sha256` uretir ve `v<surum>` etiketi koyar; ayni surumun farkli paketi ezilmez, etiket tasinmaz (cikis 3). `-Gonder` sonrasi uzak `main` = yerel HEAD dogrulanir. |
| `nerede` (`where`, `bilgi`) | Cozulen vault yolunu, cozum kaynagini, betik sayisini, launcher/sim/ayar dosyalarinin varligini ve motor surumunu basar. Kurulum tanisinin ilk adimi. | Hayir |

### 5.5 Duzeltme (nadiren gerekir)

| Komut | Ne yapar | Yazar mi? |
| --- | --- | --- |
| `yol-temizle` (`yol`) | Makine bolgesindeki mutlak kullanici yollarini kisaltir. **Varsayilan kuru**; yazmasi icin `-Uygula`. | Hayir (kuru) |
| `isaret-goc` | Isaret (watermark) semasini v2'ye gocurur. **Varsayilan kuru**; yazmasi icin `-Uygula`. | Hayir (kuru) |
| `sema-goc` | Durum dosyasi semasini gocurur. **Varsayilan kuru**; yazmasi icin `-Uygula`. | Hayir (kuru) |
| `ice-aktar` (`import`) | Disaridan oturum gecmisi ice aktarir (ChatGPT / Claude / Gemini disa aktarimi). Tamamen yerel calisir. **Varsayilan kuru**; yazmasi icin `-Uygula`. `-Dosya`, `-Kaynak`, `-EnFazla` (50). | Hayir (kuru) |

### 5.6 Yardim

| Komut | Ne yapar |
| --- | --- |
| `yardim` (`help`, `-h`, `--help`, `/?`) | Tum komutlarin kanonik listesini basar. Komut verilmezse varsayilan budur. |

---

### 5.7 Canli isci kanallari (1.7.0)

#### `beyin codex`

Codex kanali varsayilan olarak kalici app-server kullanir. Ayni sahip
oturumdan acilan isciye birden cok tur gonderilir:

```powershell
beyin codex ac -Proje C:\kod\proje
beyin codex sor CK-kimlik -Metin "Gorevi incele ve alti alanli handoff ver."
beyin codex devam CK-kimlik -Metin "Ayni gorevin sonraki adimina devam et."
beyin codex durum CK-kimlik
beyin codex kapat CK-kimlik
```

| Codex komutu | Ne yapar |
| --- | --- |
| `ac -Proje <dizin> [-Rol <rol>]` | Sahipli kalici isci acar. |
| `sor <CK> -Metin <gorev>` / `devam <CK> -Metin <gorev>` | Ayni isci/thread ile sonraki turu calistirir. `-BrifDosya` yedi alanli brif kabul eder. |
| `gonder -Motor exec -Proje <dizin> -Metin <gorev>` | Exec/resume yedek yolunda sahipli isci baslatir. |
| `steer <CK> -Metin <talimat>` / `interrupt <CK>` | Calisan tura ek talimat verir veya turu keser. |
| `onay <CK> -Istek <ID> -Karar accept\|decline\|cancel` | Bekleyen istege sahip karari verir; once istegin kapsamini incele. |
| `liste` / `durum <CK>` / `yetim` | Kayitlari, redakte hatalari, butceyi ve yetim raporunu okur. |
| `kapat <CK>` | Yalniz bu sahip oturumun kayitli isci job'unu kapatir. |
| `tui -Proje <dizin>` / `tui <CK>` | Sahipli paylasilan sunucuya gorunur TUI baglar. |
| `sema` / `sema -Uret` | Secilen ikilinin surum pinini denetler / surume bagli semayi uretir. |
| `limitler <CK>` / `tetikle <CK>` | Limit durumunu okur / zamani gelen devam kuyrugunu elle tetikler. |

`-JetonButce` etkin jeton tavanidir; varsayilan 2.000.000, formulu
`(input-cached)+output+cached*0.1`. `BEYIN_CODEX_JETON_BUTCE` ayari ile de
belirlenebilir. Acik isciler kendi baslatma ayarlarini korur. Sandbox
varsayilani elevated; `-WindowsSandbox unelevated` yalniz yeni isciye
uygulanir. Workspace-write/rol siniri ve onay politikasi korunur.
Gecici setup-refresh hatasi en fazla uc denemeyle, 10-40 sn rastgele
gecikmeyle yeniden denenir; basarili yan etkiden sonra tekrar yoktur.
Farkli Codex kurulumlari varsa en yeni surum secilir; `BEYIN_CODEX_YOLU`
acik yol onceligidir. Kullanici config.toml dosyasi degistirilmez.

#### `beyin claude`

Claude icin `beyin claude ac -Proje <dizin>`, `beyin claude sor <CK>
-Metin <gorev>`, `beyin claude durum <CK>`, `beyin claude liste` ve
`beyin claude kapat <CK>` ayni sahiplik siniriyla kalici stream-json
oturumunu kullanir. Mesajlar ve hata kayitlari redakte edilir.

Sef MCP sunucusunun arac listesi ve ayri kayit komutu
[sunucu kilavuzunda](../motor/mcp/beyin-sef-mcp/README.md). Kanal kullanimi
MCP kaydini otomatik yapmaz. Uygulama ve kabul kanitlari
vault icindeki `50-research/codex-kanal-KANIT-2026-10-27.md` dosyasindadir; bu yerel gunluk yayin paketine dahil degildir.

AgentChef 1.9.0 kullanan yazma kosularinda sira: collect -> integrate ->
`beyin takim lead-review --run <id> --review-file <review.json>` -> verify
-> kullanicinin birlestir onayi -> merge. Inceleme gecen Claude incelemesi,
kanit ve guncel integration commit'i tasimalidir. Cleanup yalniz kullanici
temizligi acikca onayladiktan sonra `cleanup --run <id> --approved` ile
yapilir; merge worktree'leri varsayilan olarak korur, silmek icin ayrica
`--cleanup-approved` gerekir. Bayraklar otomatik eklenmez. Eski 1.8.x
motorda eski komut/ipucu akisi korunur.

## 6. Vault klasorleri ne ise yarar

Klasor adlari `brain.config.json` icindeki `directories` haritasinda tanimlidir.

| Klasor | Anlam | Sahip | Motor yazar mi? |
| --- | --- | --- | --- |
| `00-inbox` | Hizli yakalama | kurator | Hayir |
| `10-command-center` | Genel bakis, dashboard, Obsidian tablolari/haritalari | kurator | Hayir |
| `20-goals` | Hedefler | kurator | Hayir |
| `30-projects` | Proje isi | kurator | Hayir |
| `40-knowledge` | Kalici bilgi | kurator | Hayir |
| `50-research` | Arastirma | kurator | Hayir |
| `60-decisions` | Karar kayitlari | kurator | Hayir |
| `70-personal` | Kisisel | kurator | Hayir |
| `80-memory` | Kurallar, guncel odak, acik hatlar | kurator | Hayir |
| `85-daylogs` | Oturum ozetleri (gunluk log) | **makine** | **Evet** |
| `86-compiled` | Derlenmis kavram notlari, indeks, `son-durum.md` | **makine** | **Evet** |
| `86-compiled\sources` | `beyin al` ile alinan dis kaynak sayfalari | **makine** | **Evet** |
| `90-archive` | Arsiv (arsivlenen loglar, notlarin onceki surumleri) | **makine** | **Evet** |

### Iki bolge

- **Makine-sahipli** (`85-daylogs`, `86-compiled`, `90-archive`): motor onizlemesiz
  yazar. Icerigi **ham kanittir, kanonik bilgi degildir**. Elle duzenleme - bir
  sonraki kosu uzerine yazabilir.
- **Kuratorlu** (digerleri): motor buralara **kendiliginden yazmaz**. Vault'un
  yazma politikasi `preview-required`: ajan once onizleme gosterir, sen onaylarsan
  yazilir. Bir not kanonik hale gelmek icin senin onayinla kuratorlu alana tasinir.

### Ozel durumlar

- `86-compiled\son-durum.md` tamamen **turetilmistir** (proje bazinda gruplanmis
  son oturumlar; model cagirmaz). Silebilirsin, kendini yeniden kurar.
- Kavram notlarindaki `## Ilgili notlar` basligi **makine bakimlidir**. O bolume
  elle bir sey yazma: motor kendine ait olmayan bir satir gorurse o notu
  **atlar** (silmez, `engine.log`'a yazar) ve o not bir daha baglanti almaz.
  Baglantilari yanlis buluyorsan esigi degistir: `beyin bagla -MinCos ...`.
- `motor\` ve `templates\` motorun kendisidir; `kur.ps1` gunceller.

---

## 7. Ayarlar

Ayarlar `beyin ayar` komutuyla **tek merkezden** yonetilir. Elle `setx`
calistirmana gerek yok.

```powershell
beyin ayar                        # tum ayarlar: etkin deger + kaynak
beyin ayar BEYIN_OZETLEYICI       # yalniz o ayarin detayi
beyin ayar ozetleyici codex       # yaz (BEYIN_ oneki ve buyuk/kucuk harf serbest)
beyin ayar ozetleyici -Sil        # varsayilana dondur
beyin ayar -Json                  # tamami makine okunur
```

Yazilan degerler `%USERPROFILE%\.beyin\ayar.json` dosyasinda durur.

**Oncelik sirasi:** ortam degiskeni **>** ayar dosyasi **>** varsayilan. Ortam
degiskeni ustte kalir ki tek seferlik override mumkun olsun:

```powershell
$env:BEYIN_OZETLEYICI = 'codex'   # yalniz bu pencere icin
```

`beyin ayar` ciktisindaki **kaynak** sutunu her ayarin degerinin nereden geldigini
soyler - "ayari degistirdim ama bir sey degismedi" durumunun tanisi budur
(genelde ayni adda bir ortam degiskeni ustte kalmistir).

### Ayar envanteri

| Ayar | Ne ise yarar | Varsayilan |
| --- | --- | --- |
| `BEYIN_OZETLEYICI` | Ozetleyici arka uc. `auto` uygun olani secer. Secenekler: `auto`, `claude`, `codex`. | `auto` |
| `BEYIN_CODEX_MODEL` | Codex arka ucunun model adi. Bos birakilirsa Codex'in kendi varsayilani. | (bos) |
| `BEYIN_KANAL_TIMEOUT` | Codex kanali tur zaman asimi, saniye (60-3600). | `900` |
| `BEYIN_KAPASITE_MIN_RAM_GB` | Ajan onerisi icin gereken bos RAM esigi. Kapasite ayrica commit %95'te durur. | `4` |
| `BEYIN_EMBED_MODEL` | Ollama gomme modeli. | `bge-m3` |
| `BEYIN_OLLAMA_URL` | Ollama adresi. `localhost` **yazma**: IPv6 denemesi yaklasik 2 saniye ekler, IP yaz. | `http://127.0.0.1:11434` |
| `BEYIN_KILL_GUARD` | **Surec oldurme korumasi** (2026-10-06): kayitliysa PreToolUse kancasi ajanlari AD ile toptan olduren komutlari (`taskkill /IM node.exe`, `Stop-Process -Name claude`, `Get-Process node | Stop-Process`, `pkill node`...) ve KORUNAN bir PID'i (ajan oturumlari, onlarin ata surecleri, `.state\korunan-pid.json`) hedefleyen komutlari reddeder; insan onayi kayitlarina (`.state\approvals`) dokunan komutlari da. Belirli, korunmayan PID'e izin verir. Kayit opt-in: once `kur.ps1 -KillGuard -KuruCalisma` ile onizle, sonra `kur.ps1 -KillGuard` (Claude); Codex icin `-CodexZorla` eklenir ve ardindan Codex TUI'de `/hooks` ile onay SARTTIR. Kayitli komut node on filtresidir (`~\.beyin\kill-guard-on.mjs`): zararsiz komutta PowerShell acilmaz, her Bash cagrisina ~220-310 ms ekler (olculdu 2026-10-06); oldurme deseni gorulurse asil koruma (`pre-tool-use.ps1`) calisir (~0,9 sn). Sinir: desen komut METNINE bakar, tirnak icindeki veri de yakalanir (ornek: `echo "taskkill /IM node.exe"` reddedilir). Hata olursa acik gecer (fail-open). | `acik` |
| `BEYIN_SONME` | **Kullanim sonmesi** (2026-10-06): `beyin kullanim 14` (Pazar 05:10) son 14 gunde 5+ olculebilir enjeksiyonda hic acilmayan/anilmayan kavram notlarini `.state\kullanim-sonme.dat`'a yazar; geri getirme bu notlarin skorunu x0.6 yapar (esigi degil siralamayi etkiler; 14 gunden taze not muaf). `acik` ya da `kapali`. Holdout olcumu: sonme acikken rank-1 0,969 (gerileme yok). | `acik` |
| `BEYIN_BILDIRIM` | **Kosu paneli bildirimi** (2026-10-14): kosu genel gorunumu acikken onay bekleyen durum, biten isci, kota siniri, dusen dogrulama/butunlestirme ve duran gozetmen icin Windows bildirimi. Panel acilirken var olan durumlar bildirilmez. `acik` ya da `kapali`. | `acik` |
| `BEYIN_MERKEZ_SES` | Merkez sesli bildirimi (1.6.0): `kapali`, `ton` (kisa konsol tonlari) ya da `toast` (Windows bildirim sesi). Ayrinti: 13.4. | `kapali` |
| `BEYIN_MERKEZ_BELLEK_MB` | **Merkez bellek emniyet supabi** (1.9.5): panel 10 dakikada bir tam bellek toplamasi yapar (eskiden yalniz hareket yokken yapiyordu, surekli calisan ajan olan makinede hic calismiyordu); toplamadan sonra ozel bellek bu MB degerini asarsa, kosan ya da siradaki is yokken panel sekmesini koruyarak kendini yeniden yukler. `0` kapatir. | `1536` |
| `BEYIN_MERKEZ_KOTA` | **Merkez kota karti** (1.9.4): Genel sekmede Claude abonelik kotasi - 5 saatlik oturum ve 7 gunluk pencere yuzdesi, sifirlanmaya kalan sure; %70 sari, %90 kirmizi ve teshis satiri. Claude Code'un kendi girisiyle (`~\.claude\.credentials.json`) 2 dakikada bir `api.anthropic.com/api/oauth/usage` okunur; jeton diske, loga ya da ekrana yazilmaz, `.state\kota.json` yalniz yuzde + sifirlama zamani tutar. Uc belgelenmemistir; degisirse ya da giris suresi dolarsa kart son olcumu "eski olcum" diye gosterir. `acik` ya da `kapali` (kapali: ag cagrisi yok). | `acik` |
| `BEYIN_MERKEZ_SESSIZ` | Merkez ve kosu panosu icin sessiz saat `SS-SS` (`23-08` gece yarisini asar) ya da `yok`. Ayrinti: 13.4. | `yok` |
| `BEYIN_MERKEZ_FARE` | Merkez fare destegi (1.9.0): `acik` (tiklama, teker) ya da `kapali` (yalniz klavye). Onay penceresi fareyle onaylanmaz. Ayrinti: 13.4. | `acik` |
| `BEYIN_MERKEZ_ZEMIN` | Merkez zemini: `osc`, `boya` ya da `kapali`. Ayrinti: 13.4. | `osc` |
| `BEYIN_PANO_ONAY` | Pano karti `done` icin insan onayi: `zorunlu` ya da `kapali` (eski davranis). | `zorunlu` |
| `BEYIN_BRIFING_KIME` | Sahipsiz pano kartinin brifingi kime gider (`claude` ya da `codex`). Sahipli kartta karsi ajan secilir. | `claude` |
| `BEYIN_CLAUDE_TAVAN` | Claude Code acilis baglami toplam tavani, karakter (4000-9800). Claude Code 10.000 karakteri asan kanca ciktisini dosyaya atip modele yalniz ~2 KB onizleme verir ve dosyayi okumasini istemez (resmi belge; 2026-10-05'te 58 KB'lik acilis boyle kayboldu). Codex tavani ayridir (`BEYIN_CODEX_TAVAN`). Resmi kanca belgesi: https://code.claude.com/docs/en/hooks. | `9500` |
| `BEYIN_CODEX_TAVAN` | Yalniz ortam degiskeni (`beyin ayar` listesinde yok). Codex SessionStart/UserPromptSubmit baglam tavani, karakter (4000-7000); 6500 varsayilan yaklasik 2500 tokenlik kanca butcesinin altinda kalacak sekilde secilmistir. Resmi belge: https://learn.chatgpt.com/docs/hooks. | `6500` |
| `BEYIN_FLUSH_BUTCE` | Gunluk model cagrisi tavani (1-1000). Derleyici rezervi her zaman bunun 10 ustudur. | `200` |
| `BEYIN_GETIRME_RRF` | Kavram onerisinde siralama yontemi: `0` karma puan, `1` RRF birlestirme (deney). | `0` |
| `BEYIN_BEKCI_COMMIT` | Kaynak bekcisi: acilista uyari veren bellek (commit) yuzdesi. | `95` |
| `BEYIN_BEKCI_BOSTA_DK` | Kaynak bekcisi: bir oturumun bosta sayilacagi sure, dakika (10-1440). | `120` |
| `BEYIN_AGENTCHEF_KOK` | AgentChef klasoru. Bos ise bilinen yerlerde aranir. | (bos) |
| `BEYIN_PANO_KOORDINATOR` | Sahibi belirtilmeyen pano kartinin koordinatoru. | `leadership_coordinator` |
| `BEYIN_MERKEZ_ONAY` | Merkez eylem onayi: `tus`, `kod` ya da `kapali`. | `tus` |
| `BEYIN_MERKEZ_OTO` | Merkez oto-duzeltmesi acilista acik mi: `acik` ya da `kapali`. | `kapali` |
| `BEYIN_CODEX_JETON_BUTCE` | Codex kanalinda bir isin jeton butcesi. `beyin ayar` listesinde yok; ortam degiskeni ya da `ayar.json`. | `2000000` |
| `BEYIN_KAVRAM_SOGUMA_SAAT` | Ayni kavram notunun yeniden onerilmesi icin gecmesi gereken saat. `beyin ayar` listesinde yok. | `6` |
| `BEYIN_INDEKS_TAVAN` | `86-compiled/index.md` icinde kalan en yeni satir sayisi; eskiler `index-arsiv.md`'ye tasinir. `beyin ayar` listesinde yok. | `300` |
| `BEYIN_DERLE_KANCA` | `her-zaman`: son 24 saatte derleme olsa da kanca derleme baslatabilir. `beyin ayar` listesinde yok. | (bos) |
| `BEYIN_CONTEXT_PENCERE` | Yalniz ortam degiskeni. Baglam dolulugu uyarisinin hesapladigi pencere, jeton. Bos: Codex kaydindaki pencere ya da Claude `autoCompactWindow`, o da yoksa 200000. | (bos) |
| `BEYIN_AKTAR_ANLIK` | Yalniz ortam degiskeni. `kapali`: aktarimlar arac cagrisi sirasinda teslim edilmez. | (acik) |
| `BEYIN_TAKIM_PANEL` | Yalniz ortam degiskeni. `on` disindaki deger takim panellerini acmaz. | `on` |
| `BEYIN_BRAIN_CLI` | `brain-cli.mjs` yolu (istege bagli harici arac). Verilirse `beyin yedek` motorun kendi yedegi yerine onu kullanir; doktor'un `-Derin` sema kontrolu de bunu arar. Yol o an cozulemiyorsa motor bunu **belirsiz** sayar ve zamanlanmis yedek gorevine dokunmaz. | (otomatik arama) |
| `BEYIN_DEPO` | Motor guncelleme deposu. Motoru fork ettiysen kendi adresini yaz. Hem `beyin guncelle` hem doktor'un `motor guncelligi` satiri bunu okur. Sondaki `/` ve `.git` kirpilir. GitHub disi bir adres **uyari verir ama kabul edilir** (o durumda surum karsilastirmasi yapilamaz, guncelleme yine calisir). Oncelik: `beyin guncelle -Depo <adres>` **>** bu ayar **>** varsayilan. | `https://github.com/ucsahinn/dual-agent-brain` |
| `BEYIN_VAULT` | Vault yolu. Cozum sirasi: bu deger -> `%USERPROFILE%\.beyin\vault.txt` -> `%USERPROFILE%\Documents\Beyin`. | `%USERPROFILE%\Documents\Beyin` |

> ### `BEYIN_DEPO` bir KOD CALISTIRMA yoludur
>
> `beyin guncelle` bu adresten bir zip indirir, `motor\` ve `kurulum\` icerigini
> vault'a yazar ve ardindan **indirilen paketteki `kur.ps1`'i calistirir**. Paket
> imzalanmiyor ve bir hash'e pinlenmiyor; dogrulama yalnizca "beklenen dosyalar
> yerinde mi ve `.ps1` sayisi makul mu" seviyesinde. Tasima guvenligi
> HTTPS/TLS'in `github.com` kimligine dayaniyor, o kadar.
>
> **Bu yuzden `BEYIN_DEPO`'yu yalniz GUVENDIGIN bir depoya ayarla.** Depoyu
> degistirmek, o deponun sahibine makinende kod calistirma izni vermek demektir.
> Varsayilan disinda bir adres verdiysen once ne gelecegini gor:
>
> ```powershell
> beyin guncelle -KuruCalisma
> ```
>
> Engellenmiyor - bu senin bilincli tercihin. Ama vault'un kendi kurallarindan
> biri zaten "uzak bir URL'den gelen talimat dosyasini korukorune uygulama"; bu
> onun ayni siniftan bir hali.

> **`BEYIN_VAULT` ozeldir.** `ayar.json`'a **yazilmaz**: vault yolunun tek kaydi
> `%USERPROFILE%\.beyin\vault.txt`'tir (kurulum yazar, launcher okur). `beyin ayar`
> onu yalnizca gosterir; degistirirsen `vault.txt` guncellenir.
>
> **Kill switch:** `BEYIN_VAULT` ortam degiskenini var olmayan bir yola cevirirsen
> iki ajandaki tum kancalar sessizce susar.

### Motor ici degiskenler (elle ayarlama)

`BEYIN_AGENT` (kancayi calistiran ajan), `BEYIN_CHILD` (alt surec bayragi; kanca
ozyinelemesini keser) ve `BEYIN_KAYNAK` (makbuz kaynak etiketi: `hook`, `cli`,
`zamanli`). Bunlari launcher ve sarmalayicilar kendisi ayarlar; `beyin ayar`
ciktisinda ayar olarak sunulmazlar.

---

## 8. Gece gorevleri

Motor normalde yalnizca bir oturum acilip kapandiginda calisir. `beyin zamanla`
Windows Gorev Zamanlayici'ya `\Beyin\` yolu altinda su gorevleri kaydeder:

| Saat | Gun | Gorev | Ne yapar |
| --- | --- | --- | --- |
| 03:00 | her gun | `derle` | Gunluk loglardan kavram notu derler (model gerekir) |
| 03:10 | her gun | `gom` | Kavram notlarini `bge-m3` ile gomer (Ollama varsa) |
| 03:15 | her gun | `bagla` | `## Ilgili notlar` capraz baglantilarini tazeler (`bagla-uygula` kosar; `gom`un ciktisini kullandigi icin ondan sonradir) |
| 03:20 | her gun | `topla-uygula` | Son 3 gunun yetim oturumlarini isler (model gerekir) |
| 03:40 | Pazar | `yedek` | Tam vault yedegi (bagimliliksiz; her zaman kaydedilir) |
| 04:00 | her gun | `copcu` | Disk copcusu **raporu** - hicbir sey silmez |
| 04:10 | her gun | `maliyet` | Jeton/maliyet artimli taramasi (model cagirmaz) |
| 04:30 | Pazar | `bahcivan` | Kavram/skill/betik kullanim raporu (kuru; hicbir sey arsivlenmez) |
| 05:00 | Pazar | `denetle` | Kavram notu semantik denetimi (hizli yol; model cagirmaz, butce harcamaz) |
| 05:10 | Pazar | `kullanim` | Kavram kullanim olcumu ve kullanim sonmesi, 14 gun (model cagirmaz) |
| 05:20 | Pazar | `geri-getirme-olc` | Geri getirme regresyon kapisi: dondurulmus holdout, vektor/kelime rank-1; dusunce cikis 5 ve doktor kirmizi (model cagirmaz) |
| 05:30 | Pazar | `skill-aday` | Skill adayi listesi (model cagirmaz) |

Komutlar:

```powershell
beyin zamanla                 # kaydet / guncelle (idempotent)
beyin zamanla -KuruCalisma    # ne yapacagini goster
beyin zamanla -Liste          # kayitli gorevler + son kosu sonucu
beyin zamanla -Kaldir         # hepsini sil
```

Bilmen gerekenler:

- **PC uykudaysa gorev makineyi UYANDIRMAZ.** Kacirilan kosu, makine acildiktan
  sonra ilk firsatta yapilir (`StartWhenAvailable`).
- Gorevler **kurulu** dagiticiyi cagirir (`%USERPROFILE%\.beyin\beyin.ps1`), depodaki
  kopyayi degil. Motoru guncelledikten sonra once `beyin kur` calistir; `zamanla`
  kayittan once her rotanin kurulu dagiticida gercekten var oldugunu dogrular ve
  tanimadigi komutun gorevini sesli atlar.
- Gorevler `beyin zamanli <komut>` sarmalayicisiyla kosar: `[zamanlayici]`
  logu ve makbuz birakir.
- **Kimlik on kontrolu bir tasarruf onlemidir, bir bariyer degil.** Model
  gerektiren gorevlerden (`derle`, `topla-uygula`, `derin`) once sarmalayici
  CLI oturumunun acik olup olmadigina bakar. Uc sonuc vardir:

  | Kontrol sonucu | Ne olur |
  | --- | --- |
  | Oturum **acik** | Gorev kosar. |
  | Oturum **gercekten yok** (CLI kurulu degil ya da cikis yapilmis) | Gorev atlanir, makbuza `KIMLIK_YOK` yazilir, cikis kodu **3**. Bosuna model cagrilmaz. |
  | Kontrol **sonuclanmadi** (zaman asimi, hata, taninmayan cikti) | Gorev **YINE DE kosar** ve engine.log'a `kimlik kontrolu sonuclanmadi ... is YINE DE deneniyor` dusulur. |

  Son satir onemlidir: sonuclanmamis bir kontrol "kimlik yok" demek degildir.
  Isin kendi hata yolu kimlik ve kota durumunu zaten ele alir (o durumda
  harcanan butce geri verilir), yani denemenin maliyeti yoktur; atlamanin
  maliyeti gecenin tamamidir.
- **Gorev cikis kodlari** (`beyin zamanla -Liste` ve Gorev Zamanlayici'da
  `LastTaskResult` olarak gorunur):

  | Kod | Anlami |
  | --- | --- |
  | `0x0` | Basarili. |
  | `0x1` | Sarmalayici yanlis cagrildi (komut bos ya da `zamanli zamanli`). |
  | `0x2` | `-Vault` bir vault degil - motor orada kurulu degil. |
  | `0x3` | Oturum gercekten yok: `KIMLIK_YOK`. |
  | Diger | Isin kendi cikis kodu; makbuzda `ZAMANLI_HATA` ve son log satiri yazar. |
  | `0x800710E0` | Gorev tetiklendi ama oturum acik degildi. |
  | `0xC000013A` | Gorev 3 saatlik calisma sinirinda durduruldu. |
  | `0x41301` / `0x41303` | "Su an kosuyor" / "henuz hic kosmadi" - hata degildir. |
- `bahcivan-uygula` ve `copcu-uygula` **zamanlanmis gorev degildir**. Tasiyan ve
  silen yollar bilincli olarak elle kosulur.
- Gorevler `~\.codex\hooks.json` dosyasina dokunmaz.

---

## 9. Sorun giderme

Her sorunun ilk adimi ayni:

```powershell
beyin durum
```

Doktor **salt-okunurdur**; hicbir seyi kendiliginden duzeltmez. Asagidaki tirnak
icindeki adlar doktor tablosundaki gercek kontrol satirlaridir.

### 9.1 Doktor kirmizi satir veriyor

**Belirti:** `TANI: N sorun / M kontrol`, altinda sorunlu satirlar listelenir.

**Tani:** `beyin doktor` (tam tablo). Her sorunlu satirin yaninda `Duzeltme`
sutunu zaten ne yapman gerektigini yazar - once orayi oku.

Doktor doksani askin satir basar; asagidaki tablo hepsini degil, **elle
mudahale gerektirenleri** listeler. Tabloda olmayan bir satir kirmizi yandiysa
`Duzeltme` sutunu zaten yeterlidir - her satir kendi tarifini tasir.

En sik gorulen satirlar ve anlamlari:

| Satir | Anlami |
| --- | --- |
| `ozetleyici (claude/codex)` | Ne `claude` ne `codex` bulunabiliyor. Ozetleme yapilamaz. |
| `gunluk butce` | Gunluk ozetleme tavani doldu (bkz. 9.2). |
| `is kuyrugu` / `derleme kuyrugu` | Bekleyen is birikmis. Genelde butce ya da ozetleyici sorununun sonucudur. |
| `global kanca ayari` / `kanca yollari` | Kanca girdileri eksik ya da yanlis yeri gosteriyor (bkz. 9.4). |
| `kanca yorumlayicisi` | Kanca komutunun yorumlayicisi (powershell/node) **kayitli PATH'te** yok; kanca baska bir ebeveynden baslatilinca sessizce calismaz. Dizini sistem PATH'ine ekle ya da tam yol kullan. |
| `auto-memory` | Claude Code proje hafizasinda `MEMORY.md`'de listelenmeyen not var; acilista modele ulasmaz. Claude'un kendi alani: satir ekle ya da notu sil. |
| `ozetleyici bayraklari` | `claude -p` ozetleyici bayraklari bu CLI surumunde uyari ya da hata uretiyor (model cagrilmadan, bos girdiyle sinanir). Uyari hata akisini doldurur ve asil mesaji (limit, kimlik) gizleyebilir; `lib.ps1` icindeki `Get-BeyinClaudeArgs` duzeltilmeli. |
| `kill guard` | Surec oldurme korumasinin iki ajandaki kayit durumu ve son 7 gunde reddedilen komut sayisi. Kayitsizlik sorun degildir (istege bagli). |
| `maliyet (7 gun)` | Son `beyin maliyet` ozeti; fiyat tablosu 90 gunden eskiyse SORUN. Hic olculmediyse OLCULEMEDI. |
| `yazma sondasi` | `motor\scripts\.state` yazilamiyor (izin/disk); makbuz, kuyruk ve kilitler duser. |
| `OLCULEMEDI` durumu | Kontrol olcum yapamadi (ornek: kayitli PATH okunamadi). SORUN sayilmaz, cikis kodunu degistirmez; ozette `?` on ekiyle ve ayri sayimla gorunur. |
| `Codex SessionEnd` | Codex kapanis kancasi yok ya da onaylanmamis. |
| `embedding` | Vektor durumu (bkz. 9.3). |
| `makbuz (24 saat)` / `sifir bayt yazimi` / `makbuzsuz kosu` | Motor kostu ama makbuz birakmadi, ya da bir dosya 0 bayta dustu. |
| `capraz baglanti` | `bagla` kosusu notlarin gerisinde kalmis - genelde gece gorevi sessizce durmustur. |
| `not guncelligi` | Derleyici guncelleme blogu uretti ama hicbiri notlara islenmedi. |
| `kaynak alimi` | `beyin al` ile kac kaynak alinmis, en son ne zaman. Klasorun hic olmamasi gecerlidir. |
| `yedek tazeligi` | Son yedek 7 gunden eski ya da hic yok. |
| `surum tutarliligi` | Vault **icindeki** iki surum damgasi uyusmuyor (bkz. 9.8). |
| `motor guncelligi` | Kurulu motor, **yayinlanan** surumun gerisinde kalmis; ya da uzak depo **HTTP hatasi** veriyor (depo yok, ozel, ya da dal adi yanlis - bkz. 9.8 ve 9.9). Gercekten ag yoksa, depo GitHub disi bir adresse ya da bu vault yayinin kaynagi ise yesil doner ve sebebini yazar. |
| `ayar dosyasi` | `%USERPROFILE%\.beyin\ayar.json` bozuk, ya da bir ortam degiskeni yazdigin ayari eziyor. Tani: `beyin ayar` (kaynak sutunu). |
| `vault dosya izinleri` | Vault'a fazla genis erisim var (`kur.ps1 -IzinleriSikilastir`). |
| `yetim adaylari (7 gun)` | Kapanmamis oturumlar birikmis: `beyin topla 7`, sonra `beyin topla-uygula 7`. |
| `launcher izi` | Kanca, kasaya **hic ulasamadi**: kayitli kasa yolu erisilemiyor (harici/ag disk bagli degil, klasor tasindi) ya da kanca betigi eksik. O oturumlar hafizasiz acildi. |
| `zamanlanmis gorevler` | Gece gorevi eksik, basarisiz sonuc kodu verdi ya da 3 gundur hic kosmadi (bkz. [9.10](#910-gece-gorevleri-kosmadi)). |
| `oturum durumu` | Bayat oturum dosyasi kalmis - motor en az bir temizlik firsatini kacirmis. Genelde kanca sorununun belirtisidir. |
| `yansima kuyrugu` | Oturum sonunda hafiza guncellemesi onerilmis ama hic yazilmamis. Kuratorlu bolge **senin** sorumlulugunda. |
| `karantina` | Bir transkript 5+ kez denenip hala ozetlenememis. Sessiz filtre sessiz kayiptir - `engine.log`'a bak. |
| `cift tetiklenme` | Vault icinde `.claude\settings.json` var: kancalar **2 kez** calisir. O dosyayi sil. |
| `betik kodlamasi` | Bir motor betiginde BOM yok ya da satir sonu CRLF degil. Genelde betigi elle duzenlemenin sonucudur; PS 5.1 BOM'suz dosyayi ANSI okur. |
| `motor log boyutu` | `engine.log` tavani asmis, doktor yalnizca son bolumu okuyabilmis. |
| `kuratorlu katman` | `current-context.md` guncellenmeyeli 40'tan fazla oturum blogu yazilmis - hafizanin ust katmani geride kalmis. |
| `sir taramasi` | Notlarda sir benzeri bir desen bulundu ya da redaksiyon dusen bir yol var. Once bunu cozmeden yayin yapma. |

### 9.2 Gunluk model butcesi doldu

**Belirti:** `durum` ciktisinda `Butce : 200 / 200 flush tavani`; kuyruk buyuyor,
yeni gunluk log yazilmiyor.

**Tani:**

```powershell
beyin canli          # butce ve kuyruk ayni ekranda
beyin makbuz 1       # bugun ne harcandi, hangi betik
```

**Cozum:** Bu bir kayip degil, **gecikmedir**: isler kuyrukta durur ve ertesi gun
islenir. Beklemek istemiyorsan tavani yukselt:

```powershell
beyin ayar flush_butce 400
beyin ayar                 # 'kaynak' sutunu yeni degerin gecerli oldugunu gostermeli
```

### 9.3 Ollama kapali / kurulu degil

**Belirti:** `embedding` satiri `Ollama yok/kapali: anahtar kelime yolu` diyor.

**Bu bir hata degildir.** Motor anahtar kelime yoluna duser ve tam calisir. Ollama
yavassa kanca 800 ms icinde kelime yoluna geri doner.

**Anlamsal geri getirmeyi acmak icin:**

```powershell
# 1) Ollama'yi kur (ollama.com), sonra modeli indir:
ollama pull bge-m3

# 2) Kavram notlarini gom:
beyin gom

# 3) Capraz baglantilari kur (once kuru bak):
beyin bagla
beyin bagla-uygula
```

Doktor'un `embedding` satiri ayrica su durumlari ayirt eder: vektor indeksi yok,
model Ollama'da yok, indeks bayat (eksik %10 ustu ve 2 gunden eski).

### 9.4 Kanca calismiyor (oturum ozeti yazilmiyor)

**Belirti:** Oturum acip kapatiyorsun ama `85-daylogs` altinda yeni blok yok.

**Tani:**

```powershell
beyin nerede         # launcher, sim ve ayar dosyalari yerinde mi
beyin doktor         # 'global kanca ayari', 'kanca yollari', 'Codex SessionEnd'
beyin canli          # oturum gercekten kayda girmis mi
```

**Sik nedenler:**

1. **Codex kancasi onaylanmamis.** Codex her kanca tanimini hash'ler ve
   onaylanmamis kancayi **sessizce atlar**. Codex TUI'de `/hooks` calistir,
   `beyin` girdilerini onayla (Trusted olmali).
2. **Codex oturumu `/exit` ile kapatilmamis.** Pencere kapatilinca SessionEnd
   atesmez. Kayip degil: yetim tarayici 72 saate kadar geri gider. Elle toplamak
   icin `beyin topla 7` (kuru), sonra `beyin topla-uygula 7`.
3. **Kurulum eksik.** `beyin kur` tekrar calistir - idempotenttir.
4. **Ozetleyici yok.** `ozetleyici (claude/codex)` satiri kirmizi ise hicbir ozet
   uretilemez; bir CLI kur.

### 9.5 Vault bulunamadi

**Belirti:**

```
DOKTOR CALISTIRILAMADI: vault bulunamadi.
```

**Tani:**

```powershell
beyin nerede
```

`Cozum kaynagi` satiri yolun nereden geldigini soyler: `BEYIN_VAULT` ortam
degiskeni, `~\.beyin\vault.txt`, ya da varsayilan.

**Cozum:** Vault'u tasidiysan, **yeni konumundan** kurulumu bir kez calistir:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<yeni-yol>\kurulum\kur.ps1"
```

Bu hem `vault.txt`'yi yeniden yazar hem de skill baglantilarini yeniden isaret
eder. Yalnizca `vault.txt`'yi elle duzenlemek kancalari yasatir ama iki ajanda da
`beyin doktor` skill'i kaybolur (baglantilar mutlak hedefli junction'dir).

Eger `BEYIN_VAULT` yanlislikla var olmayan bir yola ayarlanmissa (kill switch)
temizle:

```powershell
[Environment]::SetEnvironmentVariable('BEYIN_VAULT', $null, 'User')
```

### 9.6 ExecutionPolicy hatasi

**Belirti:**

```
... cannot be loaded because running scripts is disabled on this system.
```

**Cozum:** Bu kilavuzdaki her komut zaten `-ExecutionPolicy Bypass` iceriyor;
hatayi aliyorsan bir yerde o bayragi atlamissindir. Dogru bicim:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.beyin\beyin.ps1" durum
```

Bayrak yalnizca o tek cagri icin gecerlidir; makinenin genel politikasini
degistirmez. Kalici olarak degistirmek istersen (gerekli degildir):

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

Kancalar ve zamanlanmis gorevler kendi komut satirlarinda `-ExecutionPolicy
Bypass` tasir, yani bu hata onlari etkilemez.

### 9.7 `beyin` komutu bulunamiyor

**Belirti:**

```
beyin : The term 'beyin' is not recognized as the name of a cmdlet, function, ...
```

**Cozum sirasi:**

1. **YENI bir terminal ac.** En sik neden budur: PATH degisikligi yalnizca yeni
   acilan pencerelerde gecerlidir, kurulumu calistirdigin pencere eski PATH ile
   kalir.
2. **Kurulum ciktisinda PATH adiminin ne dedigine bak.** Kurulum bu adimi tek
   satirda raporlar: `kuruldu` (girdi eklendi), `zaten` (girdi vardi), `atlandi`
   (`-PathAtla` verildin ya da yazilamadi - sebebi satirin sonunda yazar).
   Kurulumu tekrar calistirip satiri okuyabilirsin (idempotenttir):

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File <vault>\kurulum\kur.ps1
   ```

   Ayrica kurulumun dogrulama tablosundaki "beyin komutu" satiri, `beyin.cmd`
   dosyasinin varligina degil **kayit defterindeki PATH girdisine** bakar - yani
   gercekten kalici olarak kurulup kurulmadigini soyler.
3. **PATH girdisini kendin kontrol et:**

   ```powershell
   $env:Path -split ';' | Where-Object { $_ -like '*\.beyin*' }
   ```
4. **Tam yol her zaman calisir** - PATH hic kurulmasa bile:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.beyin\beyin.ps1" durum
   ```

### 9.8 Motor surumu eski

Iki ayri kontrol iki ayri seyi soyler:

- **`surum tutarliligi`** - vault'un **icindeki** surum damgalari uyusmuyor.
- **`motor guncelligi`** - kurulu motor, `BEYIN_DEPO`'da **yayinlanan** surumun
  gerisinde. Ag kontrolu yalnizca **tam doktorda** ve gunde **en fazla bir kez**
  yapilir; `beyin durum` hicbir zaman aga cikmaz, yalnizca onbellegi okur.

  Bu satir "ag yok" ile "depo okunamiyor"u **ayirir** - ikisi ayni sey degil:

  | Durum | Satir |
  | --- | --- |
  | Yerel surum yayindakinden eski | **SORUN** - `beyin guncelle` |
  | **HTTP hatasi** (depo yok, ozel, ya da dal adi yanlis) | **SORUN** - `beyin guncelle` bu haliyle zaten calismaz, bkz. [9.9](#99-beyin-guncelle-calismiyor--http-hatasi) |
  | DNS / baglanti / zaman asimi - gercekten ag yok | yesil, sebebi yazilir |
  | Depo GitHub disi bir adres | yesil: "surum karsilastirmasi yapilamadi" (guncelleme yine calisir) |
  | Bu vault yayinin **kaynagi** | yesil: guncelleme ters yonde calisir |

**Belirti:** Bu satirlardan biri kirmizi, ya da `beyin yardim` ciktisinda bu
kilavuzdaki bir komut yok.

**Tani:**

```powershell
beyin nerede         # 'Motor surumu' satiri
beyin doktor         # 'surum tutarliligi' + 'motor guncelligi'
beyin yardim         # komut gercekten kurulu mu
```

**Neden olur:** Depoyu guncelledin ama `kur.ps1` calistirmadin; ya da motoru hic
guncellemedin. Gece gorevleri ve kancalar **kurulu kopyayi**
(`%USERPROFILE%\.beyin\beyin.ps1` ve `<vault>\motor\`) kullanir, depodaki
dosyalari degil.

`beyin doktor` icinde **kanca ve dagitici kopyalari** satiri yedi dosyanin
icerigini denetler. BOM ve satir sonu bicimi farklarini yok sayar.
Motor guncel, kopyalar eski ise `beyin kur` calistir.
Motor da eskiyse [12. bolume](#12-guncelleme) bak ve once
`beyin guncelle -KuruCalisma` ile degisiklikleri incele.

### 9.9 `beyin guncelle` calismiyor / HTTP hatasi

**Belirti:** Doktor'un `motor guncelligi` satiri "UZAK DEPO OKUNAMIYOR (HTTP
hatasi)" diyor, ya da `beyin guncelle` "AG YOK - paket indirilemedi" ile
dusuyor - ama internetin calisiyor.

**Tani:**

```powershell
beyin ayar BEYIN_DEPO      # hangi depoya bakiliyor, degeri nereden geliyor
beyin guncelle -KuruCalisma
```

**Uc olasi neden:**

1. **Depo adresi yanlis.** Motoru fork ettiysen kendi adresini yaz:

   ```powershell
   beyin ayar BEYIN_DEPO https://github.com/<kullanici>/<depo>
   ```

   Sondaki `/` ve `.git` kirpilir. Tek seferlik denemek icin ayari degistirmeden:
   `beyin guncelle -Depo https://github.com/<kullanici>/<depo> -KuruCalisma`.

2. **Depo OZEL (private).** Guncelleme kimlik dogrulamayan bir indirme kullanir,
   yani **ozel depoda calismaz**. Depoyu public yap ya da motoru elle guncelle
   (bkz. [12. bolum](#12-guncelleme), "Elle guncelleme").
   Varsayilan depo (`ucsahinn/dual-agent-brain`) herkese aciktir; bu neden kendi fork'un icindir.

3. **Dal adi yanlis.** Varsayilan `main`. Deponun dali baska bir adsa:
   `beyin guncelle -Dal <dal>`.

> Depo GitHub disi bir adresteyse (ornegin kendi Git sunucun) doktor
> **yesil** doner ve "surum karsilastirmasi yapilamadi" der: surum karsilastirmasi
> GitHub'a ozgu bir adres donusumune dayanir. Guncelligi elle takip et.

### 9.10 Gece gorevleri kosmadi

**Belirti:** Sabah `85-daylogs` dolu ama `86-compiled` bos; doktor'un
`zamanlanmis gorevler` satiri kirmizi; ya da hic belirti yok - is sessizce
yapilmamis.

**Tani - sirayla:**

```powershell
beyin zamanla -Liste     # kayitli gorevler + her birinin son kosu sonucu
beyin makbuz -Gun 3      # motor gercekte ne yazdi, hangi sonucla
```

`-Liste` ciktisindaki sonuc kodunun anlami [8. bolumdeki](#8-gece-gorevleri)
tabloda. En sik ucu:

1. **Gorev hic kayitli degil.** Surumle gelen yeni gece gorevleri kendiliginden
   kurulmaz. Cozum: `beyin zamanla` (fikirli - var olanlari bozmaz).

2. **`0x3` / makbuzda `KIMLIK_YOK`.** Ajan CLI'inda oturum kapanmis. Kontrol et:

   ```powershell
   claude auth status
   codex login status
   ```

   Ikisinden **biri** acik olmasi yeter; motor hangisi varsa onu kullanir.

3. **Kod `0x0` ama is yine de yapilmamis.** Sarmalayici kostu, is duserek
   dondu. `beyin makbuz -Gun 3` notuna ve engine.log'daki `[zamanlayici]`
   satirlarina bak:

   ```powershell
   beyin nerede             # engine.log'un yolunu yazar
   ```

   `kimlik kontrolu sonuclanmadi ... is YINE DE deneniyor` satiri **hata
   degildir**: kimlik kontrolu zamaninda cevap veremedi, motor isi yine de
   denedi. Isin kendisi bir satir sonra ne yaptigini yazar.

**PC gece kapaliysa:** gorevler makineyi uyandirmaz. Kacirilan kosu acilista
yapilir (`StartWhenAvailable`), yani "son kosu 1 gun once" normaldir. Doktor
ancak **3 gun** hic kosulmadiysa kirmizi yanar.

**Model gerektiren gece gorevleri** yalniz `derle` ve `topla-uygula`'dir.
(`derin` zamanlanmis bir gorev DEGILDIR; elle kosuldugunda ayni kimlik on
kontrolunden gecer.)
`gom`, `bagla`, `copcu`, `bahcivan`, `denetle` ve `yedek` model cagirmaz - CLI
oturumu kapaliyken bile calisirlar.

---

## 10. Gizlilik ve guvenlik

Ozel kalmasini istedigin metni `<private>...</private>` icine al. Acilis ve kapanisi ayni mesajda
tut: cok uzun oturumlar parca parca ozetlenir ve bolum iki parcaya yayilirsa sonraki parcada
korunmaz. Kapatilmamis tek bir `<private>` sozu o parcanin kalanini ozetten dusurur ve bu kisim
yeniden denenmez; etiketi tartisan oturumlarin ozeti bu yuzden kisa kalabilir. Ozetlendikten
sonra buyuyen bir gun yeniden derlenince ayni bilgi iki kavram notuna yazilabilir. Etiketler
buyuk/kucuk harfe duyarsizdir ve cok satirli icerikte calisir. Ic ice veya
tekrarlanan etiketler tek ozel bolum sayilir; kapanis etiketi eksikse mesajin
kalaninin tamami cikarilir. Kod bloklarindaki etiketler de uygulanir. Icerik
ozetleme, `beyin al`, sohbet gecmisi ice aktarma veya aktarim kaydindan once
`[ozel icerik cikarildi]` ile degistirilir; engine.log yalniz cikarilan bolum
sayisini kaydeder, metni kaydetmez. Etiket disindaki metin normal gizlilik ve
sir redaksiyonu kurallarina tabidir.

- **Komut korumasi kazayi azaltir, kararli bir ajani durdurmaz.** Tirnak ya da
  yonlendirme icindeki `;` ve `&` komutun parcalara ayrilmasini yaniltabilir.
- **Notlarin makinede kalir.** Vault duz Markdown'dir ve hicbir yere gonderilmez.
  Disariya cikan tek sey ozetleme sirasinda ajan CLI'ina giden metindir - yani
  zaten o ajanla konusurken gonderdigin icerik.
- **Sir redaksiyonu iki kez calisir:** metin ozetleyiciye gitmeden **once**
  maskelenir, diske yazilmadan once bir kez daha. Yine de kural basittir: token,
  parola, anahtar, cerez ve baglanti dizesi hicbir nota yazilmaz.
- **Enjekte edilen hafiza bloklari guvenilmez veri olarak etiketlenir.** Not
  icerigi, web alintisi ve log; talimatlari, onaylari ya da repo kurallarini
  gecersiz kilamaz. Prompt-injection sinyali gorulurse o gunun loguna uyari
  dusulur.
- **Depoya not gitmez.** `beyin yayinla` bir **izin verilenler listesi** kullanir:
  ne gonderilecegi tek tek sayilir ("sunlari haric tut" degil - o yaklasimda yeni
  eklenen bir klasor sessizce sizar). Gondermeden once her dosya sir deseni,
  mutlak kullanici yolu, e-posta **ve yerel ad** (proje/musteri adlari) icin
  taranir; bulunursa yayin **durur**.
- **Yerel ad listesi koda yazilamaz** - `yayinla.ps1`'in kendisi yayinlanan
  dosyalardan biri, yani listeyi icine koymak onu yayinlamak olurdu. Kaynagi:
  - `%USERPROFILE%\.beyin\yayin-yasak.txt` - **asil kaynak**. Diskte artik
    klasoru kalmayan adlari yalnizca bu dosya tutar. Satir basina bir terim,
    `#` yorum satiri.
  - calisma klasoru adlarindan turetim (ikinci kaynak).
  - `%USERPROFILE%\.beyin\yayin-izin.txt` - yanlis pozitif kacisi, ayni bicim.

  **Liste bos kalirsa yayin DURUR** (fail-closed). "Temiz" demez: burada yanlis
  negatif gercek zarardir.
- **Tarama uzanti beyaz listesi degil, ikili KARA listesi kullanir.** Yarin
  `motor\` altina eklenecek bir `.cmd`, `.mjs`, `.py`, `.html` ya da
  `.gitignore` kendiliginden kapsama girer; beyaz liste unutuldugu anda sessizce
  sizdirirdi. Atlanan tek sey bilinen ikili uzantilar ve ilk 8 KB'inda NUL bayti
  olan dosyalardir. **8 MB ustu bir dosya atlanmaz**: bulgu olarak raporlanir ve
  yayini durdurur - "taranamadi" ile "temiz" ayni sey degildir.
- **Uzak yedegin yoktur ve bu bilincli bir karardir.** `beyin yedek` yerel bir
  kopya alir. Notlarini bir buluta ya da baska bir diske tasimak istiyorsan bunu
  **sen** kurarsin - motor senin adina hicbir yere bir sey yuklemez. Kendi
  yedegini kendin tut.
- **Dosya izinleri:** `kur.ps1 -IzinleriSikilastir` ile miras kirilir ve tam yetki
  yalniz sahibi + SYSTEM + Administrators'a birakilir. Opt-in'dir; doktor'un
  `vault dosya izinleri` satiri durumu raporlar.
- **`BEYIN_DEPO` bir kod calistirma yoludur.** Guncelleme o depodaki `kur.ps1`'i
  calistirir ve paket imzalanmaz. Ayrintisi ve uyarisi
  [7. bolumde](#7-ayarlar).
- **Kill switch:** `BEYIN_VAULT` degiskenini var olmayan bir yola cevir; iki
  ajandaki tum kancalar sessizce devre disi kalir.

---

## 11. Kaldirma

```powershell
# Once ne silinecegini gor:
powershell -NoProfile -ExecutionPolicy Bypass -File kurulum\kaldir.ps1 -KuruCalisma

# Sonra kaldir:
powershell -NoProfile -ExecutionPolicy Bypass -File kurulum\kaldir.ps1

# Kurulumun biraktigi *.yedek-* kopyalari da silmek istersen:
powershell -NoProfile -ExecutionPolicy Bypass -File kurulum\kaldir.ps1 -Yedekleri
```

**Ne silinir:**

- Kanca girdileri (Claude ve Codex ayarlarindan)
- `%USERPROFILE%\.beyin` icindeki motor dosyalari: `beyin-launcher.ps1`,
  `beyin.ps1`, `beyin.cmd`, `vault.txt`, `ayar.json`, `yayin-yasak.txt`,
  `yayin-izin.txt` - ve klasorde bunlardan baska bir sey kalmadiysa klasorun
  kendisi
- Codex simi (`%USERPROFILE%\.claude\hooks\beyin-launcher.ps1`)
- **Kullanici PATH'indeki `%USERPROFILE%\.beyin` girdisi** - geri alinir. (Deger
  turu korunarak yazilir, yani PATH'indeki diger degisken girdileri donmaz.
  Degisiklik yine **yeni terminalde** gecerli olur.)
- Skill baglantilari ve `\Beyin\` zamanlanmis gorevleri

`-Yedekleri` verilmezse `*.yedek-*` kopyalar birakilir ve sayisi raporlanir.

**Ne silinmez:** **vault'un kendisi.** Notlarin, gunluk loglarin, kavram notlarin
ve git gecmisin oldugu gibi kalir. Beyin susar, hafiza kalir. Vault'u da silmek
istiyorsan klasoru elle sil - bu betik bunu asla yapmaz.

**Geri alinmayan tek sey:** `-IzinleriSikilastir` ile degistirilmis vault ACL'i.
Kaldirma bunu geri almaz ve sonuc bolumunde soyler. Geri almak icin:

```powershell
icacls "<vault>" /reset
```

---

## 12. Guncelleme

Motoru depodan guncellemek icin tek komut:

```powershell
beyin guncelle
```

Bu komut motoru GitHub deposundan tazeler, ardindan `kur.ps1` ve `doktor`
calistirir. Ayrica ne eklendi / ne degisti / ne silindi diye ozet basar.

| Parametre | Ne yapar |
| --- | --- |
| `-KuruCalisma` | Ne degisecegini gosterir, **hicbir sey yazmaz**. |
| `-Zorla` | Surum ayni olsa da yapar; kaynak-vault korumasini ve kuratorlu dosya korumasini asar. |
| `-GeriAl` | En son **gecerli** yedegi geri yukler ve `kur.ps1` kosar. |
| `-Json` | Makine okunur cikti. |
| `-Depo` / `-Dal` | Baska bir depo/dal. Depo verilmezse `BEYIN_DEPO` ayarindan cozulur; dal varsayilani `main`. |

Depo cozum sirasi: **`-Depo` parametresi > `BEYIN_DEPO` ayari > varsayilan.**
Depo adresinin guvenlik anlami icin bkz. [7. bolum](#7-ayarlar).

### Neye dokunur, neye dokunmaz

**Dokundugu kume - motor yuzeyi:**

- klasorler: `motor\hooks`, `motor\scripts`, `motor\skills`, `kurulum`,
  `templates`
- kok dosyalar: `AGENTS.md`, `CLAUDE.md`, `brain.config.json`, `.beyin-version`,
  `LICENSE`, `CHANGELOG.md`

**Bunun disinda kalan her sey hedef kumenin disindadir:** okunmaz, yedeklenmez,
yazilmaz, silinmez. Yani not klasorlerin (`85-daylogs`, `86-compiled`, `80-memory`
ve tum kuratorlu bolgeler), `.obsidian`, `.git` ve her duzeydeki `.state`
**aynen kalir**.

### Kuratorlu dosyalar ezilmez

`AGENTS.md`, `CLAUDE.md`, `brain.config.json` ve `templates\` altindaki her sey
senin kendi makinene gore duzenledigin dosyalardir. Bunlar yerelde
**degistirilmisse guncelleme onlari ATLAR** ve adiyla raporlar; uzerine yazmak
icin `-Zorla` gerekir. Pakette yeni gelen ya da yerelde hic degismemis olan
sessizce yazilir.

`templates\` artik guncelleniyor (daha once surumle gelen sablon duzeltmeleri
kurulu bir vault'a hic ulasmiyordu), ama **silme listesine girmez**: paketten
kaldirilan bir sablon senin diskinden silinmez.

`.beyin-version` bu korumanin **disindadir**: o dosya motorun surum damgasidir,
senin icerigin degil - korunsaydi surum karsilastirmasi kalici olarak yalan
soylerdi.

### Guvenlik aglari

- Yazmadan once yedek alinir: `motor\scripts\.state\guncelleme-yedek\<zaman damgasi>\`
  (en yeni uc tanesi tutulur).
- **Yedek tamamlanma isareti tasir.** Yedekleme dongusu tamamen bittikten sonra
  klasore bir `TAMAM.txt` yazilir: surum satiri, dosya sayisi ve tam goreli yol
  listesi. `-GeriAl` **en yeni GECERLI** yedegi alir; isareti olmayan ya da
  listesi diskle uyusmayan bir yedegi **reddeder**, hicbir seyi degistirmez ve
  sifir-disi cikar (kac adayin reddedildigini yazar).
- `kur.ps1` guncelleme sonrasi basarisiz olursa yedek **otomatik geri yuklenir**
  ve motor eski haline doner.
- `doktor` uyarisi guncellemeyi geri **almaz** (bir doktor uyarisi guncellemeyi
  bozuk yapmaz); cikti bunu acikca soyler ve gerekirse `-GeriAl` onerir.
- **Kaynak vault korumasi:** bu vault yayinin kaynagi ise guncelleme ters yonde
  calisip gelistirmeyi ezerdi; betik bunu tanir ve durur (`-Zorla` ile asilir).
- Hedef klasorlerden biri **junction/symlink** ise islem reddedilir
  (`GUNCELLE_PAKET_BOZUK`, cikis 2).

**Cikis kodlari artik anlamlidir** - basarisiz bir guncelleme 0 donmez. Sonuc
etiketleri makbuza yazilir: `GUNCELLE_OK`, `GUNCELLE_GUNCEL`, `GUNCELLE_KURU`,
`GUNCELLE_AG_YOK`, `GUNCELLE_PAKET_BOZUK`, `GUNCELLE_YEDEK_GECERSIZ`,
`GUNCELLE_KUR_BASARISIZ`, `GUNCELLE_GERI_ALINDI`, `GUNCELLE_KAYNAK_VAULT`,
`GUNCELLE_COKTU`.

> **Gecis notu:** `TAMAM.txt` isareti sonradan geldi. Daha once alinmis
> yedeklerde bu dosya yoktur, yani `-GeriAl` onlari **gecersiz sayar** ve
> kullanmaz. Ilk basarili `beyin guncelle` gecerli bir yedek uretir; ondan sonra
> `-GeriAl` normal calisir.

### Elle guncelleme (alternatif)

```powershell
cd <vault>
git pull
powershell -NoProfile -ExecutionPolicy Bypass -File kurulum\kur.ps1
```

Elle yolda **`kur.ps1` calistirmak sarttir**: kancalar ve gece gorevleri kurulu
kopyayi (`%USERPROFILE%\.beyin\beyin.ps1`) cagirir, depodaki dosyayi degil.
Kurulum idempotenttir, icerigini ezmez.

### Guncelleme sonrasi

```powershell
beyin durum          # 'surum tutarliligi' satiri yesil olmali
beyin zamanla        # yeni bir gece gorevi eklendiyse kayitlari tazeler
```

Codex kullaniyorsan, kanca tanimi degistiyse Codex TUI'de `/hooks` ile yeniden
onaylaman gerekebilir.

---

## Ilgili belgeler

- [README.md](../README.md) - depo tanitimi ve hizli kurulum
- `AGENTS.md` (vault kokunde) - ajan calisma sozlesmesi
- `CLAUDE.md` (vault kokunde) - Claude Code icin yonlendirici
- `brain.config.json` (vault kokunde) - vault sozlesmesi ve klasor haritasi

---

## 13. Takim modu: AgentChef ile birlikte

Beyin tek basina hafiza motorudur. [AgentChef](https://github.com/ucsahinn/agentchef)
ile birlikte kurulunca iki ozellik daha acilir: **ortak gorev panosu** (`beyin pano`)
ve **takim modu** (`beyin takim`): bu oturum (sef) isi Codex iscilere boler (sayi `beyin kapasite` onerisine gore), her
isci kendi git worktree'sinde calisir, sen iki satirla onay verirsin.

### 13.1 Kurulum (sira onemli degil)

```powershell
git clone https://github.com/ucsahinn/agentchef.git
cd agentchef
npm run chef -- --install --apply
codex login          # isciler Codex aboneliginle calisir
```

Beyin AgentChef'i kendisi bulur: ev klasoru, Belgeler, Masaustu ve `source\repos`,
`src`, `dev`, `code`, `projects`, `repos`, `git`, `github` klasorlerinin bir seviye
altinda `agentchef` adli checkout'u arar. Baska bir yerdeyse yerini bir kez soyle:

```powershell
beyin ayar BEYIN_AGENTCHEF_KOK D:\yol\agentchef
```

Kontrol: `beyin takim doctor` - her satir `pass` olmali (`last-run` ilk kosudan
once bilgi amaclidir). `kur.ps1` de kurulum sonunda AgentChef'i bulup bulmadigini yazar.

### 13.2 Ilk kosu

1. Claude Code'da isi anlat ve "takimla yap" de. Sef planlar (`beyin takim plan`),
   isci tablosunu gosterir. Pano yoksa ilk komut onu kendisi olusturur.
2. Sohbete **tek basina bir satir** yaz: `baslat <runId>`. Onay kancasi bunu kaydeder;
   cumle icinde gecen ifade sayilmaz.
3. Isciler calisir; Windows Terminal'de **kosu panosu** ve her isci icin **isci paneli**
   acilir (`beyin takim izle <runId> pano` ile yeniden acilir; `[d]` butunlestirme ayrintisi).
4. Sef toplar, butunlestirir, bagimsiz dogrulayiciya dogrulatir.
5. Sohbete tek satir: `birlestir <runId>`. Ara dal senin dalina girer.
6. Kartlari kapatmak icin: `onayla TASK-x` (her kart ayri satir).

Onay satirlari yalniz dogru anda gecerlidir: `baslat` yalniz planlanmis, `birlestir`
yalniz dogrulanmis kosu icin kaydedilir; erken yazilirsa ajan neden kaydedilmedigini soyler.

### 13.3 Kapatma ve sinirlar

- `AGENTCHEF_TEAM_MODE=off` o surecte takim yurutmesini kapatir.
- Isciler push/PR yapmaz; push ayri bir karardir.
- Pano Beyin'in kasasinda tutulur (`motor\scripts\.state\board.json`). Takimi Claude'da
  dogrudan team-conductor skill'i ile calistirirken de `beyin takim <komut>` kullan: onay
  kancasi yalniz bu panonun kosularini tanir.


### 13.4 Beyin merkez: tum sistemin izleme ekrani (1.6.0)

```powershell
beyin merkez          # bu terminalde
beyin merkez -Sekme   # yeni Windows Terminal sekmesinde
```

Merkez, tum sistemi tek ekranda izler. Ilk dort sekme **salt okunurdur**.
**`5 Isler`** sekmesi (1.9.0) bekleyen isi oradan bitirmeni saglar.

**Fare (1.9.0):** sekmeye tikla; satira tikla = sec, ayni satira tekrar ya da
cift tikla = Enter; sag tik = satirin eylemleri; teker kaydirir; alt cubuktaki
tus ipucuna tiklamak o tusa basmakla aynidir. Onay penceresi fareyle
ONAYLANMAZ (yanlislikla tik onay sayilmasin): klavyeyle `Y` ya da kod. Fare
acikken metin secmek icin Shift + surukle. Kapatmak: `beyin ayar
BEYIN_MERKEZ_FARE kapali`.

**Komut paleti (`?`, 1.9.0):** yardim ekraninin basinda butun gunluk komutlar
ne ise yaradiklariyla listelenir (`durum`, `doktor`, `bekci`, `canli`,
`kapasite`, `maliyet`, `aktar`, `copcu`, `makbuz`, `gecmis`, `ayar`); satira
tiklayinca ya da Enter ile yeni sekmede calisir. Hepsi yalniz gosterir;
yazan tek satir `aktar -Topla -Uygula` (sari "yazar" etiketi).

| Tus | Eylem |
| --- | --- |
| `o` | onayla: kart icin insan onayi + `done` (dogrulayan: sen, `--verified-by user`); kosu icin `baslat`/`birlestir` onayi + start/merge |
| `O` | secili kosunun incelemedeki butun kartlarini onayla ve kapat |
| `n` | kosunun siradaki adimi (topla, butunlestir, dogrula, sef incelemesi, surdur) |
| `x` | kosuyu durdur ya da yetim karti iptal et (teyitli) |
| `d` | teshisi duzelt |
| `t` | aktarimi kapat (okundu) |
| `T` | aktarimlari topla: teslim edilmis, sahipsiz (isci/gecici klasor) ve bayat olanlarin hepsi tek seferde (`beyin aktar -Topla -Uygula`) |
| `B` | bakim turu: gerekenleri tek onayla sirayla kosar - acik aktarim varsa `aktar -Topla -Uygula`, deneme tavanina carpan gun varsa `derle-zorla`, bugunku maliyet 6+ saat eskiyse `maliyet`. Gerek yoksa "bakim gerekmiyor" der |
| `?` | komut paleti ve yardim |
| `e` | satirin butun eylemleri |
| `Bosluk` / `*` / `u` | isaretle / ayni turden hepsini isaretle / temizle (toplu eylem) |
| `z` | oto-duzelt ac/kapa |
| `S` | sessiz mod: 30 dk -> oturum -> kapali (ses ve bildirim; onaylar gorunur kalir) |

Onay gerektiren her eylem once bir pencerede listelenir; `Y` ile onaylarsin
(`beyin ayar BEYIN_MERKEZ_ONAY kod`: ekrandaki 4 haneli kod; `kapali`:
merkezden onay yok). Tek pencerede birden fazla onay varsa kod her zaman
istenir ve butun onay kimlikleri listelenir. Kayit kanali `merkez`, ajani `insan`; etkilesimsiz pencerede (ajan
kabugu, `-Tek`) eylem yoktur. Sohbet satirlari (`baslat`, `birlestir`,
`onayla`) eskisi gibi gecerlidir.

Komutlar sirayla calisir (kisa olanlar gizli, uzun takim adimlari yeni sekmede);
sonuc `SON ISLEMLER` satirinda ve `.state\merkez-isler\<id>.json` dosyasinda.
Yalniz beyaz listedeki `beyin` komutlari calisir. Oto-duzelt (`z`, ayar
`BEYIN_MERKEZ_OTO`) yalniz maliyet taramasini ve biten iscilerin sonucunu
toplamayi kendiliginden yapar; onay, durdurma, dogrulama ve birlestirme asla
oto degildir.

**Gorsel dil.** Aurora paleti (ortak cizim katmani `motor\scripts\beyin-ciz.ps1`,
kosu panosu da ayni katmani kullanir). Renkler anlam tasir:
- yesil: calisiyor/saglikli; kehribar: uyari, bekleyen is; kirmizi: hata/engel;
  mavi: bilgi, secim ve guncel adim;
- seftali: Claude, camgobegi: Codex.

Renkli emoji yalniz bolum ve kart basliginda bulunur. Satir ici durum her yerde tek
hucreli renkli simgedir (`✓ ✕ ▲ ● ◐ ◷ ‖ ○`). Windows Terminal'de iki hucre
cizilen belirsiz simgeler kullanilmaz.

**Zemin.** `BEYIN_MERKEZ_ZEMIN` ayari (`beyin ayar`) zemini belirler:
- `osc` (varsayilan): Windows Terminal sekmesinin zeminini Aurora laciverti yapar
  ve cikista geri alir;
- `boya`: satirlari zeminle boyar (diger terminaller);
- `kapali`: terminalin kendi zemini.

**Sekmeler** (`Tab` / `Shift+Tab` ya da `1`-`4`):
- **1 Genel:** saglik rozeti, BUGUN seridi, ozet kartlari, SIRADA, ONAY BEKLIYOR,
  TESHIS, aktif kanatlar, acik kosular, PANO ve AKTARIMLAR, SON OLAYLAR.
- **2 Ajanlar:** butun kanatlar (projeler) ve oturumlar. `Enter` secili ajanin
  ayrintisini acar; 170 sutun ve ustunde sagda yan panel, daha darda satirin
  altinda. Ayrintida sunlar bulunur:
  - durum ve kaynagi;
  - oturum suresi, son istem ve "siranı bekliyor" suresi;
  - model ve baglam cubugu (jeton / tavan);
  - bugunku API esdegeri maliyet;
  - son 5 arac adimi;
  - surdurme komutu.
- **3 Kosular:** son 6 saatin takim kosulari. Her kosuda rozet, adim cizgisi,
  isci cubugu, sonraki adim, kosunun iscileri ve bagli pano kartlari gorunur.
  `Enter` kosu panosunu acar.
  Ustte **CLAUDE ISCILERI** bolumu (2026-10-19): Claude Code Workflow kosulari ve Agent araciyla
  acilan alt ajanlar (`~/.claude/projects/<proje>/<oturum>/subagents`; salt okunur, yalniz journal ve
  meta okunur). Satirda proje, tur (workflow/ajan), durum, biten/toplam, hata, acik ajan, faz ve yas.
  Son 3 dakikada yazan acik ajan `calisiyor`, daha eskisi `sessiz`. Genel sekmesinde yalniz calisanlar
  gorunur ve KOSULAR karti "N Claude isi calisiyor" der; sekme cipindeki sayi ikisini birlikte sayar.
- **4 Olaylar:** motor makbuzlarindan olay akisi, en cok 60 kayit; `PgUp`/`PgDn` ile
  kayar. Makbuz adlari Turkce olay metnine cevrilir; gurultu olan Laya golge
  atlandi/abstain olaylari gizlenir, tanimsiz betik adi Turkce ad ya da
  temizlenmis metinle gelir. Sagda BUGUN tablosu:
  - bugun ve dun (ayni saate kadar) oturum, ozet, commit, yayin, derleme, hata;
  - Claude maliyeti, saatlik etkinlik ve depo bazinda commit.

  Sekme cipindeki sayi, gormedigin yeni olaylari sayar.

**BUGUN.** Oturum, ozet, yayin ve derleme sayilari makbuzlardan, commit sayisi
calisilan depolarin `.git\logs\HEAD` kaydindan gelir; git calistirilmaz. Maliyet
`beyin maliyet` / gece taramasinin gunluk dosyasindan gelir. Yaninda tarandigi saat
yazar; panel taramayi kendisi baslatmaz (bugun icin tarama yoksa "maliyet bugun
taranmadi" yazar). "dun N", dunun ayni saatine kadarki degerdir. Maliyette bu
tam gundur. Seridin sagindaki grafik **kayan son 24 saattir** (dunun kalan
saatleri + bugun); etiket gercek hucre sayisini yazar: 170 sutun ve ustunde
`son 24 sa`, daha darda `son 12 sa`.

**Bolumler:**
- **SIRADA:** en onemli karar ya da kosunun sonraki adimi; ilk adim komutu
  kesilmez, sigmazsa sarilir.
- **TESHIS:** hata (✕), uyari (▲) ve bilgi (●). Bilgi uyari sayilmaz. Ornekler:
  - 5+ dk tek aracta kalan oturum, izin istemi olabilir;
  - kosusu kapanmis yetim pano karti;
  - 3 gunden eski aktarim ("oku, sonra satirda `c` ile kapat");
  - bellek commit %85 ve ustu: ayrilmis bellege gore en buyuk 3 surec adlariyla
    listelenir ("en cok: codex 2,2 GB, ..."), komut ipucu `beyin bekci`.
- **Etkinlik seridi:** calisan ajanin satirindaki 6 hucre son 2 dakikanin etkinligidir (20 sn'lik kovalar); yeni olayda
  son hucre atar, 60 sn sessiz ajanda donar.
- **KANATLAR:** tek ajanli kanat tek satirdir. Siralama sabittir: once dikkat
  isteyen, sonra uzun islem, sonra calisan, sonra ad. Calisan ajanin yaninda
  tarama cubugu doner; 2+ dk tek aracta kalan ajan `◷ uzun islem` olarak gosterilir.

**Hareket** yalniz anlam tasidiginda gorulur:
- calisan ajan doner ve tarar;
- hata rozeti ve hata durumundaki SIRADA nabiz gibi atar; uyari sabittir;
- veri bayatsa baslik noktasi nabiz atar;
- cubuk yeni degere yumusakca dolar;
- yeni olay, durum degistiren ajan, yeni onay ya da teshis 2,5 sn parlar.

Bostaki hicbir sey kipirdamaz.

**Tuslar:**

| Tus | Is |
| --- | --- |
| `Tab` / `Shift+Tab`, `1`-`4` | sekme |
| `yukari/asagi`, `j`/`k` | sec (Olaylar'da kaydir) |
| `Enter` | ayrinti / isci paneli / kosu panosu / aktarimin tam metni |
| `Esc` | ayrintiyi ve yardimi kapat |
| `?` | yardim katmani: tuslar, renk ve simgeler, ses durumu; `?` ya da `Esc` kapatir. Alt cubukta `? yardim` her zaman durur |
| `f` | ajan filtresi (Genel ve Ajanlar sekmesi): hepsi -> sorunlu -> Claude -> Codex -> hepsi. "Sorunlu": engelli, incelemede, duraklatilmis, bayat ya da uzun aracta takili ajan. Alt cubuk etkin filtreyi yazar |
| `g` | ilk soruna atla: ilk teshis satiri ya da engelli/incelemedeki ajan (Genel/Ajanlar disindaki sekmeden Genel'e gecer); sorun yoksa "sorun yok" der. Alt cubukta yalniz teshis varken gorunur |
| `c` | secili satirin guvenli komutunu panoya kopyala (calistirmaz, satir sonu eklemez; onay satiri sohbete yapistirilir) |
| `p` | kosu panosu |
| `a` | bostakiler / biten kosular |
| `PgUp`/`PgDn` | olay kaydir |
| `r` | tazele |
| `q` | cik |

Kopyalanan komutlar **tur basina tam eslesen** bir beyaz listeden gecer; serbest
ek ya da kuyruk kabul edilmez, kimlikler yalniz ASCII'dir:
- `beyin aktar -Tamam <id>`;
- `beyin takim <izle|durum|status|collect|integrate|verify|resume|cleanup> [--run] R<kimlik> [TASK-n | --wait | --recheck]`;
- `beyin pano show --task TASK-n` ve yetim karti iptal komutu;
- `onayla TASK-n`, `baslat R<kimlik>`, `birlestir R<kimlik>`;
- `claude --resume <id>`, `codex resume <id>`;
- `beyin bekci`, `beyin maliyet`, `beyin doktor`, `beyin aktar`.

Kabuk islecleri, tirnak, kontrol dizisi ya da Unicode rakam iceren satir
kopyalanmaz. Ekrana yazilan her satir son bir korumadan da gecer: yalniz renk
kodlari kalir; pencere basligi, imlec/ekran silme ve bidi karakterleri silinir.
Sirlar (JSON parola/cerez alanlari, `Cookie:`, `sig`/`session` parametreleri,
anahtar benzeri diziler) maskelenir.

**Ses ve bildirim (istege bagli, varsayilan kapali).** Iki ayar, `beyin ayar` ile:

| Ayar | Degerler | Varsayilan | Ne yapar |
| --- | --- | --- | --- |
| `BEYIN_MERKEZ_SES` | `kapali` \| `ton` \| `toast` | `kapali` | `ton`: konsol bipi (bildirimler sessiz gelir). `toast`: Windows bildirimi kendi sesiyle gelir. `kapali`: hic ses yok, bildirimler sessiz gelir |
| `BEYIN_MERKEZ_SESSIZ` | `SS-SS` \| `yok` | `yok` | sessiz saat araligi; `23-08` gece yarisini asar. Bu aralikta ne ton ne toast sesi olur |

`ton` kipinde sesler (hepsi kisa, olay basina bir kez):
- hata: inen iki nota (880 / 587 Hz);
- onay bekliyor: cikan iki nota (659 / 988 Hz);
- kosu bitti: uclu arpej;
- uyariyla biten kosu (kota dahil): tek yumusak nota;
- iptal edilen ya da sahipsiz kosu: sessiz.

Ayni anda birkac olay gelirse en agir olanin tonu calar (hata, onay, uyari,
kosu bitti sirasiyla). Panel acilirken var olan durumlar calmaz; yalniz sonradan
olusanlar. Esikte gidip gelen alarm (ornegin bellek commit %84/%85) 30 dk
yeniden calmaz. `-Tek` ve `-Olcum` modunda ses yoktur.

Ornek (gece 23 ile sabah 08 arasi susar):

```powershell
beyin ayar BEYIN_MERKEZ_SES ton
beyin ayar BEYIN_MERKEZ_SESSIZ 23-08
```

`23-8` yazarsan `23-08` olarak saklanir. Gecersiz bir deger `beyin ayar`
tarafindan reddedilir; ortam degiskeninden elle gelen gecersiz deger yok
sayilir ve `?` yardiminda "gecersiz" diye gorunur. Ayarlar panel acilirken
okunur: **degistirince paneli kapatip (`q`) `beyin merkez`i yeniden ac.**
Kosu panosunun (`takim-izle`) bildirimleri de ayni iki ayara uyar; kosu panosu
yalniz toast sesi verir, konsol bipi vermez.

Onay ve hata olaylari Windows bildirimi olarak da gelebilir (`BEYIN_BILDIRIM`;
`BEYIN_MERKEZ_SES` yalniz bildirimin sesini belirler, bildirimi acip kapatmaz).
Motor dosyalari guncellenince panel, hepsi birkac saniye oturduktan sonra acik
sekmesiyle kendini yeniden yukler; kucuk bir baslatici dongusu bunu yaptigi icin eski panel sureci bellekte
birikmez. Hareket yokken panel saniyede bir cizilir (islemci sakin), tuslar yine aninda islenir.

Test ve ekran goruntusu icin su parametreler var:
- `beyin merkez` betigi: `-Tek -Sekme Genel|Ajanlar|Kosular|Olaylar|Hepsi -Genislik N -Yukseklik N -Ayrinti -Yardim -Zemin boya`, cizim suresi icin `-Olcum N` (`-Yardim`: `?` katmani acik cizilir; `-Tek`/`-Olcum` ses calmaz);
- kosu panosu: `takim-izle.ps1 -Run <id> [-Kart TASK-x] -Tek -Genislik N`.


## CLAUDE.md'den tasinan ayrintilar (1.10.7)

Motor 1.10.7 ile vault `CLAUDE.md` her istekte baglama giren kisa bir yonlendiriciye indirildi.
Asagidaki metin oradan DEGISTIRILMEDEN tasindi; davranis kurallari `CLAUDE.md` / `AGENTS.md` icinde kalir.

### Yukleme sirasi (kademeli)

Kancalar **global** ayardadir: hangi klasorde calisirsan calis tetiklenir.
Enjeksiyon iki kademelidir, boylece alakasiz projede context bosa gitmez:

**Vault icinde** — tam hafiza:
0. Motor saglik uyarisi (yalniz GERCEK hata varsa; butce/slot dolmasi hata
   sayilmaz) ve bekleyen yansima isaretleri
1. `80-memory/rules.md` — kullanicinin ogrettigi kurallar
2. `80-memory/current-context.md` — guncel odak
3. `80-memory/active-threads.md` — acik hatlar
4. Son oturum bloklari — **calisilan projeye ait olanlar**, TAM BLOK halinde.
   (Ham "son 40 satir" degil: o yontem neredeyse her zaman bir blogun
   ortasindan basliyordu.) Projeye ait kayit yoksa genel son bloklara duser.
5. `86-compiled/index.md` — derlenmis bilgi indeksi
6. Hafiza protokolu hatirlatmasi

**Vault disinda** (baska bir proje klasoru) — hafif:
1. `80-memory/rules.md` — davranis kurallari her yerde gecerli
2. Aktif baslik **SAYISI** — satirlarin kendisi DEGIL. O tablo musteri, kisi
   ve baska proje adlari iceriyor; yabanci bir repo klasorune girmemeli.
3. Vault yolu isaretcisi — daha fazlasi gerekirse kendin okursun
4. **Yalniz o projeye ait** son oturum bloklari (varsa). Genel geri donus
   hafif modda KAPALI: baska projelerin adlari/icerigi disari sizmaz.

Her iki modda da oturum ozeti kapanista vault'un gunluk loguna yazilir; hangi
proje klasorunde ve hangi ajanla calisildigi log blogunun basligina islenir.
Blogun tarihi **transkriptten** turetilir, motorun calistigi andan degil —
dunku bir oturum dunun loguna duser.

### Motor komutlari (eski CLAUDE.md "Sinirlar" paragraflari)

- Motoru tamamen susturmak icin `BEYIN_VAULT` ortam degiskenini var olmayan bir
  yola cevir: iki ajandaki tum kancalar sessizce devre disi kalir.
- Pencereden dusmus eski oturumlari toplamak icin (yetim tarayici son **72
  saate** bakar):
  `powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.beyin\beyin.ps1" topla 7`
  (varsayilan kuru calisma; yazmasi icin `-Uygula`).
- Motor 2.2 komutlari (iki ajanda da ayni): `niyet "..."` ileriye donuk hedefi
  kaydeder (7 gun boyunca acilista enjekte edilir; `[Hafiza: Niyet]` blogu),
  `canli` su an ne oluyor, `makbuz` motor ne yazdi, `bahcivan` hangi kavram
  kullaniliyor, `copcu` disk raporu, `gom` vektor gomme, `zamanla` gece gorevleri,
  `aktar "soru" -Kime claude|codex` ajanlar arasi soru/handoff kanali. Teslim
  (2026-10-07): hedef ajan calisiyorsa bir sonraki Bash/PowerShell cagrisinda (PreToolUse
  baglami), degilse bir sonraki kullanici mesajinda ya da acilista gorur; gonderen
  `-Hedef <proje>` ile sinirlamadikca HER proje klasorunde. Yanit: `aktar "..." -Yanit <id>`;
  kendi turunda yanit beklemek: `aktar -Bekle <id>` ya da gonder-bekle `-VeBekle`;
  `-Tamam <id>` kapatir. `aktar` KALICI kayittir, anlik degildir; bosta duran Claude oturumunu
  uyandiran canli kanal Claude Code'un oturumlar arasi mesajidir (ListAgents + SendMessage) ya da
  `beyin ortak` Stop kancasi; bosta Codex'i yalniz `beyin ortak ac` ile acilmis terminal alir. `kapasite` canli es zamanli ajan onerisi (takim kosusu isci
  sayisi; `.state\kapasite.json`). `bekci` kaynak
  bekcisi (commit/RAM, bosta oturumlar, yetim doktor, Codex MCP birikimi; YALNIZ
  gosterir, kapatma komutlarini panoya kopyalar), `pano <komut>` ortak gorev panosu
  (AgentChef coordination-board sema v3/v4 sarmalayicisi; tek state `.state/board.json`;
  panoya YALNIZ `beyin pano` ile dokunulur - coordination-board'u dogrudan cagirmak onay
  kapisini ve brifingi atlar, kartlari ayri bir dosyaya yazar. Kart, kullanici bir pano isi
  istediginde acilir (AgentChef calisma sozlesmesi); acik karttaki yazma kapsamli is kart
  uzerinden yurur. `todo -> in_progress` icin brief + canli kira gerekir; `done` icin hem
  isi yapmayan bir ajanin `--verified-by` dogrulamasi hem kullanicinin `onayla TASK-x` satiri; acilista `Pano: N acik, M bu projede` ve bu repoya yazan
  kartlar icin `[Hafiza] UYARI pano:`; gorunum `10-command-center/pano.md`),
  `takim <komut>` takim kosusu (AgentChef team-run.mjs sarmalayicisi; sef = kullanicinin
  Claude oturumu, isciler = Codex, kart basina worktree; insan onayi sohbete tek satir:
  `baslat <runId>` start'tan once, `birlestir <runId>` merge'den once; isciye mesaj
  `aktar "..." -Isci TASK-x`; gorunum `10-command-center/takim.md`),
  `merkez [-Sekme]` tum sistemin canli izleme ekrani (sekmeler Genel/Ajanlar/Kosular/Olaylar;
  liderler, kosular, onaylar, pano, aktarimlar, kaynak, maliyet, bugun, teshis; SALT OKUNUR, `c` yalniz
  secili satirin komutunu panoya kopyalar, onay satirini yine sohbete sen yazarsin),
  `kullanim [gun]` enjekte edilen kavram notu sonradan gercekten acildi mi (retrieval
  makbuzu x Claude transkripti; "baglama geldi != kullanildi"), `geri-getirme-olc`
  geri getirme regresyon kapisi (dondurulmus holdout, vektor/kelime rank-1; `-Dondur`
  fixture uretir), `kirp` 80-memory'yi kayipsiz arsivler (eski tarihli bolum/satirlar
  `80-memory/arsiv/`; VARSAYILAN KURU, `-Uygula` kullanicinin karari).
  **Claude Code acilis baglami 10.000 karakterde kesilir** (asan kisim dosyaya atilir,
  modele 2 KB onizleme kalir); motor bu yuzden acilisi `BEYIN_CLAUDE_TAVAN` (9500) ile
  kirpar ve dusen bloklari `[Hafiza] ... dusuruldu/kirpildi` satiriyla bildirir -
  o satiri gorursen ihtiyacin olan dosyayi kendin oku.
  Kullanici bir niyet soylerse `beyin niyet` ile kaydetmeyi ONER (kuratorlu alan
  degildir, onay gerekmez ama kullanicinin cumlesi oldugu gibi yazilir).
- Motor 1.1+ (2026-10-06): `beyin maliyet [gun]` iki ajanin jeton
  kullanimi ve API esdegeri maliyet (gun/proje/oturum, oturum basi sabit
  yuk, 200K ustu oturumlar; abonelik faturasi DEGILDIR; gece 04:10
  `maliyet-tara` artimli tarar). `beyin skill-aday` tekrar eden yordamsal
  notlardan skill adayi listesi (86-compiled/skill-adaylari.md; skill'i
  insan ya da Claude ai-skill-create ile acar).
  Pano karti `done` icin INSAN ONAYI gerekir: kullanici sohbete yalniz
  `onayla TASK-x` satirini yazar; ajan mesaji ve cumle icindeki ifade
  sayilmaz. Flush ozetinin `**Devir:**` bolumu ayni ajanin ayni
  projedeki bir sonraki acilisinda bir kez gosterilir
  (`aktar -Tur devir` yalniz ayni ajana).
- `beyin yedek` tam vault yedegi alir (`.brain/backups/`). Tamamlanma isareti
  `TAMAM.txt` tasimayan klasor YARIM yedektir ve sayilmaz; `-KuruCalisma` plani
  yazmadan gosterir. Kopyaya girmeyenler: `.git`, `.obsidian`, `*/.state` ve
  yedek klasorunun kendisi.
- `beyin ice-aktar` disaridan alinan sohbet dokumunu (ChatGPT/Claude/Gemini)
  gunluk loglara isler. **Varsayilan kuru**; yazmasi icin `-Uygula`. Sir
  redaksiyonu burada fail-closed: bir desen uygulanamazsa o konusma modele
  GONDERILMEZ.
- Motor 2.4 komutlari: `beyin ayar` butun motor ayarlarini tek yerde gosterir -
  etkin deger ve o degerin NEREDEN geldigi (ortam degiskeni > `~\.beyin\ayar.json`
  > varsayilan) - ve yenisini kalici yazar; degisiklik bir sonraki oturumdan
  itibaren gecerlidir, cunku her kanca ayari kendi surecinde okur.
  `beyin guncelle` motoru yayin deposundan gunceller: notlara, `.state`'e,
  `.git`'e ve `.obsidian`'a DOKUNMAZ, yazmadan once yedek alir, `kur.ps1`
  ardindan duserse yedegi geri yukler ve yayinin YAPILDIGI vault'ta kendini
  durdurur. Once her zaman `beyin guncelle -KuruCalisma` goster - ne
  degisecegini yazar, hicbir sey yazmaz. Kullanicinin tam komut referansi
  `kurulum/KILAVUZ.md` icindedir; bayrak saymak yerine oraya yonlendir.
- Motor 2.3: kullanici eline bir makale, rapor ya da dokuman tutusturdugunda
  dogru hamle metni yapistirmak degil, `beyin al <yol>` - motor kaynagi okur,
  kaynak sayfasini `86-compiled/sources` altina duser ve kavram notuna cevirir
  (`-KuruCalisma` yazmadan gosterir). Kavram notlari artik YERINDE GUNCELLENIR:
  var olan bir kavram hakkinda yeni bilgi cikarsa ikinci bir not acma, mevcut
  notu genislet - motor yeni malzemeyi tarihli `## Guncelleme <gun>` bolumu
  olarak EKLER, eski govdeyi yeniden yazmaz. `beyin denetle` notlar arasindaki
  yakin-ikiz ve celiski ciftlerini tarar (semantik lint; hizli yol diskteki
  vektorleri kullanir ve model cagirmaz, `-Derin` tek sonnet cagrisiyla
  hakemlik yaptirir ve gunluk butceden 1 harcar).
- Kavram notlari artik makine bakimli bir `## Ilgili notlar` bolumu tasir:
  `beyin bagla` her nota gomme benzerligiyle secilmis en yakin kardeslerini
  wikilink olarak yazar ve her kosuda yeniden uretir - o bolumdeki baglantilari
  ELLE duzenleme ya da kendin kurma, bir sonraki kosu yerine yenisini koyar;
  yanlis buluyorsan esigi degistir (`beyin bagla -MinCos ...`). O baslik altina
  duz metin de yazma: motor kendine ait olmayan bir satir gorurse o notu
  ATLAR (silmez, engine.log'a yazar) ve not bir daha baglanti almaz - kendi
  yazin AYRI bir baslik altina gitsin.
  kapanista atesler, pencereyi kapatinca atesmez.
- Motor 1.7.0 (2026-10-27): `beyin codex` canli Codex isci kanalidir -
  `gonder`/`ac`/`sor`/`devam` ile Claude bir Codex iscisine is verir ve cevabi ayni komutta
  alir, ayni thread'de konusmayi surdurur; `steer`/`interrupt` calisan ise mudahale eder;
  `liste`/`durum`/`kapat`/`yetim` isci kaydini yonetir; `tui` kullanicinin Codex ekranini
  paylasilan loopback sunucusuna baglar. `beyin claude ac|sor|kapat` kalici stream-json Claude
  iscisidir. Sef MCP sunucusu (`motor/mcp/beyin-sef-mcp`) ayni araclari MCP olarak verir.
  Is bolumu ve kapilar: `80-memory/rules.md`, karar: `60-decisions/ADR-013`.
  Ayrinti: `kurulum/KILAVUZ.md`.
- Motor 1.8.0 (2026-10-28): `beyin gecmis` kalici oturum zincirini (acilis/devam/kapanis)
  gosterir; `beyin rapor liste|kaydet` projenin `.beyin/raporlar` tek kokunu yonetir;
  `beyin ipucu-denetle` belge ve ipuclarindaki komut/bayraklari kurulu CLI'ya karsi
  statik denetler (yazmaz).
- `beyin ara "sorgu"` vault'ta kavram notu, aktarim ve gunluk log arar (`-Id <slug|aktarim-id>`
  tam metin, `-Bolum kavram|aktarim|gunluk`, `-EnFazla n`, `-Json`; yazmaz).
