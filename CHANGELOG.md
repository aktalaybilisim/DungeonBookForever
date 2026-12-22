# Changelog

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
