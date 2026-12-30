# Changelog

## Unreleased

- **Fixed a new Edit Mode layout that did not keep the places** of the dungeon tracker and the run window. They now start where
  they stood in the layout it was made from, also for a player with a layout for one character only, and for a copy of the
  game's own layout in a client that is not English.

### Türkçe

- **Yeni bir Düzen Modu düzeninde** zindan takipçisi ile tur penceresinin yerlerini korumaması düzeltildi. Artık düzenin
  kopyalandığı düzendeki yerlerinde başlıyorlar; yalnızca bir karaktere özel düzeni olan oyuncularda ve oyunun dili
  İngilizce değilken oyunun kendi düzeni kopyalandığında da.

## 0.3.0

- **Best items (BiS) for your class and spec** (`/dbf bis`, or the sword button in the book). One line for every slot: the
  best item, the boss, quest or vendor it comes from, and the next best ones beside it. Three lists: for your level, before
  raids and with raids. The spec follows your talents until you choose one. The best three of a slot also wear a mark in the
  bosses' loot (`[BiS]`, `[BiS 2]`), and the item's tooltip says for which list; both can be switched off. The order comes from
  WoWSims' stat values and gear sets. Lists for low levels and for a few specs are estimates, and the page says so.
- **A click on an item goes to its boss.** From the tier sets, your favourite items, the Undermine Reals' bosses and the best
  items the book now opens at the boss, scrolled to the item, with its row lit. The button at the top left takes you back to
  the page you came from.
- **Bosses' loot and tier sets are easier to read**: two items side by side, each with a larger picture in the colour of its
  quality, its name, and under it the slot, armour type and item level, or the boss.
- **Fixed a cause of a Lua error in combat on WoW Forever** (`Auras cannot be accessed when secret while tainted by
  'DungeonBookForever'`). Opening a quest from the book used the game's own quest page in a way that could leave the game's
  quest tracker blocked in combat. A quest in your log now opens on Navigator Forever's details page or, without it, at its
  place on the map with a pin. The game now opens and switches the map itself. Classic Era still opens its Quest Log.
- **A chain whose quests all have one name** (Hidden Enemies): the next quest now says which step is in your log, for example
  `In your log: Hidden Enemies (3/4)`.
- **An alert for a ninja roll**: when someone rolls Need on an item their class cannot use, a warning with a sound comes up on
  your screen. Only you see it. It can be switched off on the blacklist page.
- **Fairer marks**: a Need on a Bind on Equip item is no longer marked when the class can use the item. One the class cannot
  use is still a ninja roll, unless your BoE rule says that everyone rolls Need.
- Doubtful rolls are counted as **Suspect** in yellow, apart from the red **Ninja**. Your saved runs are corrected too.
- **The quest list looks like the game's own Quest Log**, in the book and in the tracker: the same bars, the same round marks,
  each quest with its level and name, and under it only what to do next. The coloured labels and long texts are gone; a
  quest's tooltip still has the details. There are three parts: in your log, available, and not available yet.
- **A quest chain is one row**: it says which quest to start with, who gives it, where, and in the book how far away that is.
  Click it for the way there. The nearest chain comes first. The plus sign shows the quests before it. Places need Questie.
- The tracker and the run window now stand in front of other addons' small bars and buttons that lie in the same place.
- **Fixed the book's hidden title**: the game's red countdown bar before a battleground lay over it. The book is now in front.
- The list of dungeons counts in one way: quests done and quests in all, with a check mark when a dungeon is finished.
- The book says how many quests of the other faction it hides in a dungeon.
- Without Questie, a line above the quests now says so, and whether it is missing or only switched off.
- **Fixed bosses that were never ticked off in the run window**: a boss that fights beside another one (Pimgib with Lethtendris,
  Gyth with Rend Blackhand, Mograine with Whitemane) now counts with that fight. A run you are still in is corrected too.
- **Click a boss on the dungeon's map to see what it drops.** A small window opens beside the boss with its items: hover for the
  tooltip, Shift + click to link or compare, Ctrl + click to try on, right-click to reserve or announce. It stays open until
  you close it, and you can drag it by its title. This needs Navigator Forever, in a version that shows the bosses on its
  dungeon maps.
- **Fixed empty dungeons on Classic Era**: Scholomance and Onyxia's Lair had no bosses and no loot in the book. Both are there
  now, and the Sunken Temple's trash drops are complete.
- **More loot in WoW Forever's two raids**: 63 more drops in Hyjal Summit and 30 in Barrow Deeps, most of them new recipes and
  the last bosses' items. Three items in Hyjal Summit now stand under the right boss.
- **Classic Era's tier pieces name the right place**: 16 Tier 0 pieces said only "Dungeon Drop", and the Tier 2 helmets said
  Blackwing Lair instead of Onyxia. The Tier 1 belts and bracers are in Molten Core's trash loot now. A click goes there.
- **More quests say what to do**: over 100 more on each client, also without Questie. A quest with three or more things to do
  now names them all, not only the first two. New in Dire Maul on WoW Forever: the three Enchanted Thorium Platemail quests.
- **Follows PWui Forever's theme**: with PWui Forever, the book, its menus, the dungeon tracker and the run window take your
  dark, bronze, class or own colour. The tracker and the run window go with PWui's "Action bars" box, the rest with
  "Windows". Quality colours, boss portraits and parchment stay as they are.

### Türkçe

- **Sınıfınız ve uzmanlığınız için en iyi eşyalar (BiS)** (`/dbf bis` ya da kitaptaki kılıç düğmesi). Her yuva bir satır: en
  iyi eşya, hangi bosstan, görevden ya da satıcıdan geldiği ve yanında sıradaki en iyiler. Üç liste var: seviyeniz için, baskın
  öncesi ve baskınlarla. Uzmanlık, siz seçene kadar yeteneklerinizi izler. Bir yuvanın en iyi üç eşyası boss ganimetinde de
  işaretlidir (`[BiS]`, `[BiS 2]`), eşyanın ipucu da hangi listede olduğunu yazar; ikisi de kapatılabilir. Sıralama WoWSims'in
  stat değerlerine ve setlerine göredir. Düşük seviye listeleri ve birkaç uzmanlık tahminidir; sayfa bunu yazar.
- **Eşyaya tıklayınca boss'una gidiyor.** Tier setlerinden, favori eşyalardan, Undermine Real bosslarından ve en iyi eşyalardan
  tıklayınca kitap artık o boss'ta açılıyor, eşyaya kayıyor ve satırını ışıklandırıyor. Sol üstteki düğme geldiğiniz sayfaya
  geri götürüyor.
- **Boss ganimeti ve tier setleri daha okunaklı**: eşyalar ikişer ikişer yan yana; her birinde kalite renginde çerçeveli daha
  büyük bir resim, adı ve altında yuvası, zırh türü ve eşya seviyesi ya da boss'u yazıyor.
- **WoW Forever'da savaşta çıkan bir Lua hatasının nedeni giderildi** (`Auras cannot be accessed when secret while tainted by
  'DungeonBookForever'`). Kitaptan görev açmak oyunun kendi görev sayfasını, oyunun görev izleyicisini savaşta
  engelleyebilecek biçimde kullanıyordu. Günlüğünüzdeki görev artık Navigator Forever'ın ayrıntı sayfasında, o yoksa haritada
  kendi yerinde iğneyle açılıyor. Haritayı artık oyunun kendisi açıp değiştiriyor. Classic Era yine Görev Günlüğü'nü açar.
- **Bütün görevleri aynı adı taşıyan zincirler** (Hidden Enemies): sıradaki görev artık hangi adımın günlüğünüzde olduğunu
  yazıyor, örneğin `Günlüğünde: Hidden Enemies (3/4)`.
- **Ninja zarı uyarısı**: biri sınıfının kullanamadığı bir eşyaya Need atınca ekranınızda sesli bir uyarı çıkıyor. Yalnızca siz
  görürsünüz. Kara liste sayfasından kapatılabilir.
- **Daha adil işaretler**: sınıfın kullanabildiği takılınca bağlanan (BoE) eşyaya Need artık işaretlenmiyor. Kullanamadığına
  Need hâlâ ninja sayılıyor; BoE kuralınız "herkes Need" ise sayılmıyor.
- Şüpheli zarlar kırmızı **Ninja**'dan ayrı, sarı **Şüpheli** olarak sayılıyor. Kayıtlı turlarınız da düzeltiliyor.
- **Görev listesi oyunun kendi Görev Günlüğü gibi görünüyor**, hem kitapta hem takipçide: aynı başlıklar, aynı yuvarlak
  işaretler, her görevin seviyesi ve adı, altında da yalnızca sıradaki iş. Renkli etiketler ve uzun yazılar kalktı; ayrıntılar
  görevin üstüne gelince çıkıyor. Üç bölüm var: günlüğündekiler, alınabilir olanlar, henüz alınamayanlar.
- **Görev zinciri tek satır**: hangi görevle başlanacağını, kimin verdiğini, yerini, kitapta uzaklığını da yazıyor. Yol için
  tıklayın. En yakın zincir en üstte. Artı işareti önceki görevleri açıyor. Yerler için Questie gerekir.
- Takipçi ile tur penceresi, aynı yerde duran başka eklentilerin küçük çubuk ve düğmelerinin artık önünde duruyor.
- **Kitabın kapanan başlığı düzeltildi**: savaş alanı başlamadan önce oyunun kırmızı geri sayım çubuğu başlığın üstüne
  geliyordu. Kitap artık önde duruyor.
- Zindan listesi tek biçimde sayıyor: biten ve toplam görev, zindan bitince onay işareti.
- Kitap, bir zindanda karşı tarafın kaç görevini gizlediğini yazıyor.
- Questie yoksa görevlerin üstündeki bir satır bunu söylüyor: kurulu değil mi, yalnızca kapalı mı.
- **Tur penceresinde hiç işaretlenmeyen bosslar düzeltildi**: başka bir bossun yanında dövüşen boss (Lethtendris'in yanındaki
  Pimgib, Rend Blackhand'in Gyth'i, Whitemane'in yanındaki Mograine) artık o dövüşle birlikte sayılıyor. İçinde olduğunuz tur
  da düzeltiliyor.
- **Zindan haritasında bir bossa tıklayın, düşürdükleri açılsın.** Bossun yanında eşyalarıyla küçük bir pencere açılır: üzerine
  gelince eşya bilgisi, Shift + tık ile bağlama ya da karşılaştırma, Ctrl + tık ile deneme, sağ tıkla rezerve ya da duyuru.
  Siz kapatana kadar açık kalır, başlığından sürüklenir. Bunun için Navigator Forever'ın bossları zindan haritasında gösteren
  bir sürümü gerekir.
- **Classic Era'da boş kalan zindanlar düzeltildi**: Scholomance ile Onyxia's Lair'in kitapta bossu ve ganimeti yoktu. Artık
  ikisi de var. Sunken Temple'ın yaratık ganimeti de tamamlandı.
- **WoW Forever'ın iki baskınında daha çok ganimet**: Hyjal Summit'e 63, Barrow Deeps'e 30 ganimet eklendi; çoğu yeni tarifler
  ve son bossların eşyaları. Hyjal Summit'te üç eşya artık doğru bossun altında.
- **Classic Era'nın tier parçaları doğru yeri gösteriyor**: 16 Tier 0 parçasında yalnız "Dungeon Drop", Tier 2 miğferlerinde ise
  Onyxia yerine Blackwing Lair yazıyordu. Tier 1 kemerleri ve bileklikleri de artık Molten Core'un yaratık ganimetinde.
  Tıklayınca oraya gidiyor.
- **Daha çok görev ne yapılacağını yazıyor**: iki oyun sürümünde de 100'den fazla görev daha, Questie olmadan da. Üç ya da daha
  çok hedefi olan görevler artık yalnız ilk ikisini değil hepsini sayıyor. WoW Forever'da Dire Maul'a üç Enchanted Thorium
  Platemail görevi eklendi.
- **PWui Forever'ın temasına uyuyor**: PWui Forever kuruluysa kitap, menüleri, zindan takipçisi ve tur penceresi seçtiğiniz
  koyu, bronz, sınıf ya da kendi renginize geçiyor. Takipçi ile tur penceresi PWui'deki "Aksiyon barları" kutusuna, gerisi
  "Pencereler" kutusuna bağlı. Kalite renkleri, boss portreleri ve parşömen olduğu gibi kalıyor.

## 0.2.0

- **A smaller run window**: time, experience, loot value and the boss portraits on one small card. At level 60 the bosses
  killed take the place of the experience.
- **Rolls**, **Ninja** and **Rules** on the card open a panel with the loot rolls and the group's rules. It opens upwards when
  the window is low on the screen.
- **Loot value** now counts what your looted items sell for, too. Right-click it for the gold alone.
- A reset button beside the dungeon's name saves the run and starts a new one.
- The menus and tooltips of the run window open to the side that has room.
- **Edit Mode**: the dungeon tracker and the run window are now moved in the game's Edit Mode (Esc > Edit Mode). They snap
  to the grid, the middle of the screen and the frames beside them, and each Edit Mode layout keeps its own places.
- Choose there how big each window is (50% to 150%) and when it shows: always, out of a fight, or for the tracker also only
  inside or only outside dungeons.
- Dragging a window by its title still works and now snaps too. `/dbf reset` puts them back in every layout.

### Türkçe

- **Daha küçük tur penceresi**: süre, deneyim, ganimet değeri ve boss portreleri tek küçük kartta. 60. seviyede deneyimin
  yerini kesilen bosslar alıyor.
- Karttaki **Zarlar**, **Ninja** ve **Kurallar**, zar atışlarını ve grubun kurallarını gösteren bir panel açıyor. Pencere
  ekranın altındaysa panel yukarı açılıyor.
- **Ganimet** artık topladığınız eşyaların satıcı değerini de sayıyor. Yalnızca altını görmek için sağ tıklayın.
- Zindan adının yanındaki sıfırlama düğmesi turu kaydedip yenisini başlatıyor.
- Tur penceresinin menüleri ve ipuçları boş yer olan tarafa açılıyor.
- **Düzen Modu**: zindan takipçisi ve tur penceresi artık oyunun Düzen Modu'nda taşınıyor (Esc > Düzen Modu). Izgaraya,
  ekranın ortasına ve yanlarındaki çerçevelere yapışıyorlar; her düzen kendi yerlerini saklıyor.
- Her pencerenin boyutunu (%50 ile %150 arası) ve ne zaman görüneceğini orada seçin: her zaman, savaş dışında, takipçi için
  ayrıca yalnızca zindan içinde ya da dışında.
- Başlıktan sürüklemek hâlâ çalışıyor ve artık o da yapışıyor. `/dbf reset` pencereleri bütün düzenlerde ilk yerine koyar.

## 0.1.0

The first release. Dungeon Book Forever used to be a part of Navigator Forever and is now an addon of its own. It works
alone, on WoW Forever and on Classic Era.

- **Dungeon Book** (`/dbf`): a card for every dungeon and raid of your client, with the game's own loading screen art,
  favourites, a search box and filters.
- **Quests**: every quest of a dungeon and the quests that lead to it, with who gives them and where. No other addon is
  needed; with Questie installed you see more details.
- **Tracker and pickup tour**: pin a dungeon to the screen and go from one quest giver to the next.
- **Bosses and loot**: every drop, how often players saw it fall on WoW Forever where that was recorded, trash drops, a filter for your class and a list of
  favourite items.
- **Dungeon run window** (`/dbf run`): compact minimal card with time, XP (or bosses at 60), loot value with coin icons (includes item vendor value; right-click to toggle), 2D boss portraits, header reset icon, and a smart-positioned docked popup drawer for boss drops, rolls, ninja alerts and group rules that opens upward when the card sits near the bottom of the screen and downward when there is room below. Finished runs are kept in the Run History (`/dbf history`).
- **Reserves and loot rules** (`/dbf hr`): right-click an item to reserve it, then tell the group or ask the leader. When you
  lead a dungeon group, players who join can be told about your reserved items by themselves; this is off until you tick it.
- **Need rolls that look wrong**: a Need on an item the class cannot use is marked, a doubtful one gets a question mark. Your
  own rolls are never marked, and a reserved item only counts for players who were told about it. Nothing is sent to your
  group or guild before you say yes.
- **Personal blacklist** (`/dbf ninja`): a warning when one of these players is in your group. Players with the same first
  name, or from another realm, are not mixed up.
- **Tier sets** (`/dbf tiers`): the dungeon and raid sets of every class, the Tier 0.5 quest chain step by step and, on WoW
  Forever, the Tier 1 token quests.
- **Undermine Reals** (`/dbf reals`, WoW Forever): everything the vendor sells and which bosses still give you a Real today.
- **Map**: marks on the game's own map, in TomTom, or with the arrow of Navigator Forever when it is installed.
- English and Turkish.

### Türkçe

İlk sürüm. Dungeon Book Forever eskiden Navigator Forever'ın bir parçasıydı, artık ayrı bir eklenti. Tek başına çalışır; WoW
Forever ve Classic Era'yı destekler.

- **Zindan Kitabı** (`/dbf`): oyunundaki her zindan ve baskın için oyunun kendi yükleme ekranı görseliyle bir kart, favoriler,
  arama kutusu ve filtreler.
- **Görevler**: zindanın bütün görevleri ve onlara götüren ön görevler, kimin nerede verdiğiyle. Başka eklenti gerekmez;
  Questie kuruluysa daha çok ayrıntı görürsün.
- **Takipçi ve toplama turu**: bir zindanı ekrana sabitle, görev verenleri sırayla dolaş.
- **Bosslar ve ganimet**: her eşya, WoW Forever'da kaydedildiyse kaç ganimette kaç kez düştüğü, diğer ganimet, sınıfına göre filtre ve favori eşya listesi.
- **Zindan turu penceresi** (`/dbf run`): süre, XP (60'ta bosslar), sikke ikonlu ganimet değeri (eşya satıcı değeri dahil; sağ tıkla aç/kapat), 2D boss portreleri, başlıkta hızlı sıfırlama ikonu ve ekran konumuna göre otomatik yön değiştiren açılır popup çekmecesiyle (pencere ekranın altındayken yukarı, üstündeyken aşağı açılır; boss ganimetleri, zarlar, ninja uyarıları ve grup kuralları) kompakt minimal kart. Biten turlar Tur Geçmişi'nde durur (`/dbf history`).
- **Rezerve ve ganimet kuralları** (`/dbf hr`): eşyaya sağ tıklayıp rezerve et, sonra gruba duyur ya da lidere sor. Zindan
  grubunun lideri sensen, katılanlara rezerveli eşyaların otomatik de bildirilebilir; sen kutuyu işaretleyene kadar kapalıdır.
- **Yanlış görünen Need zarları**: sınıfın kullanamayacağı eşyaya atılan Need işaretlenir, şüpheli olan soru işareti alır. Kendi
  zarların hiç işaretlenmez, rezerveli eşya da yalnızca haber verilmiş oyuncular için sayılır. Sen onaylamadan gruba ya da
  loncaya hiçbir şey gönderilmez.
- **Kişisel kara liste** (`/dbf ninja`): bu oyunculardan biri grubundaysa uyarır. Aynı ilk adı taşıyan ya da başka realmdeki
  oyuncularla karıştırmaz.
- **Tier setleri** (`/dbf tiers`): her sınıfın zindan ve baskın setleri, adım adım Tier 0.5 görev zinciri ve WoW Forever'da
  Tier 1 token görevleri.
- **Undermine Real** (`/dbf reals`, WoW Forever): satıcının sattığı her şey ve bugün hangi bossların hâlâ Real verdiği.
- **Harita**: oyunun kendi haritasında, TomTom'da ya da kuruluysa Navigator Forever'ın okuyla işaret.
- İngilizce ve Türkçe.
