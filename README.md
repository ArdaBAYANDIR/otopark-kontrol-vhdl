# Çok Katlı Otopark Kontrol Sistemi (VHDL-2008)

Tek girişli, tek çıkışlı ve çok katlı bir otoparkın bariyerlerini, kapasitesini ve kat dağılımını denetleyen VHDL-2008 tasarımı. Üst modül `otopark`. Varsayılan yapılandırma **3 kat × 10 araç**. Kat sayısı (`KAT_SAYISI`) ve kat kapasitesi (`KAT_KAPASITESI`) generic parametreleridir.

## Dosyalar

| Dosya | Görev |
| --- | --- |
| `otopark_pkg.vhd` | Kat sayacı dizisinin port tipi |
| `sensor_gecis_fsm.vhd` | A/B sensör sırasından yön algılama, zaman aşımı, hata alarmı (**Kat Geçiş FSM'i**) |
| `kapi_fsm.vhd` | Bariyer denetimi. **Giriş FSM'i** ve **Çıkış FSM'i** bu modülün iki örneğidir |
| `otopark.vhd` | Üst modül: eşzamanlama, sayaçlar, doluluk, kat ataması, alarm |
| `tb_sensor_gecis_fsm.vhd` | Sensör FSM birim testi |
| `tb_kapi_fsm.vhd` | Kapı FSM birim testi |
| `tb_otopark.vhd` | Bütün sistem testi (generic yapılandırmalarla da çalışır) |
| `Otopark_Tek_Dosya.vhd` | EDA Playground için birleştirilmiş tasarım + testbench |
| `simulasyon/otopark_simulasyonu.html` | Tarayıcıda açılan görsel ve etkileşimli simülatör |

Derleme sırası: `otopark_pkg` → `sensor_gecis_fsm` → `kapi_fsm` → `otopark` → testbench'ler.

## FSM'ler ve durum isimleri

| FSM | Kaynak | Durumlar |
| --- | --- | --- |
| Giriş FSM | `kapi_fsm` (`giris` örneği) | `KAPALI`, `GECIS_BEKLE`, `RED_BEKLE`, `ACIL_ACIK` |
| Çıkış FSM | `kapi_fsm` (`cikis` örneği) | `KAPALI`, `GECIS_BEKLE`, `ACIL_ACIK` (çıkış her zaman serbest olduğu için `RED_BEKLE` kullanılmaz) |
| Kat Geçiş FSM | `sensor_gecis_fsm` (her kat için bir örnek) | `BEKLE`, `A_ILK`, `IKISI_A_ILK`, `B_SON`, `B_ILK`, `IKISI_B_ILK`, `A_SON`, `HATA_BEKLE` |

Giriş ve çıkış kapılarının yön algılaması da kendi içlerindeki bir `sensor_gecis_fsm` örneğiyle yapılır.

## Sistem nasıl çalışır?

- **Geçiş algılama.** `00 → 10 → 11 → 01 → 00` sırası A'dan B'ye, ters sıra B'den A'ya geçiştir. Sayaçlar yalnızca tamamlanmış geçiş darbeleriyle güncellenir. Geçersiz sıra `HATA_BEKLE` durumuna götürür ve alarm üretir.
- **Kapılar.** Otopark doluyken giriş talebi reddedilir (`giris_reddedildi`). Reddedilen araç beklerken yer açılırsa, aracın geri çekilmesine gerek kalmadan bariyer açılır. Açık bariyer, sensör bölgesi boşalmadan kapanmaz.
- **Acil durum.** `acil_durum` iki bariyeri saat kenarını beklemeden açar ve açık tutar. Acil durum kalktığında bariyerler, altlarındaki araç çıkınca kapanır.
- **Kat ataması.** Giren araca, kattaki araç + o kata yönlendirilmiş araç toplamı en küçük olan kat atanır. Eşitlikte küçük numaralı kat seçilir (`atanan_kat`, 0 = aktif atama yok).
- **Doluluk.** `doluluk_yuzde` = toplam × 100 / kapasite (tam sayı). `doluluk_seviye`: `00` = %0–49, `01` = %50–79, `10` = %80–99, `11` = %100.

## Sensörlerin yönü ve varsayımlar

- Girişte A dışarıda, B içeride. Çıkışta A içeride, B dışarıda. İki kapıda da A → B normal yöndür.
- Rampada A koridora, B kata yakındır. A → B kata giriştir. Her rampanın sensör çiftini yalnızca o kata giren/çıkan araç geçer.
- Aktif sensör `1` verir. Araç geçerken iki sensörün birlikte aktif olduğu `11` örneği görülür.
- Sistem boş otoparkla başlatılır. Reset en az üç yükselen saat kenarı boyunca aktif tutulur.
- Bütün girişler iki kademeli yazmaçla saat alanına alınır.

## Hatalı sensör davranışları ve alarm

| Durum | Davranış |
| --- | --- |
| Geçersiz sıra (ör. `00 → 11`, `10 → 01`) | `HATA_BEKLE`, alarm; iki sensör boşalınca normale döner |
| Zaman aşımı (`ZAMAN_ASIMI_CEVRIM`) | Alarm; yön bilgisi silinmez, geçiş tamamlanırsa bir kez sayılır |
| B'deki araç varken tekrar `11` (geri dönüş veya arkadan takip eden araç) | Bir çevrimlik alarm; sayım değişmez |
| Ters yönde geçiş (girişten çıkış, çıkıştan giriş) | Sayılır, alarm verilir |
| Kapalı bariyerden geçiş | Sayılır, alarm verilir |
| Kat sayaçları toplamı ana sayacı aşarsa / sayaç sınırları aşılırsa | Tutarlılık alarmı |
| Toplam araç kapasiteyi aşarsa (ör. acil durumda) | Alarm |

Otopark dolu olduğu için girişte bekleyen araç zaman aşımı alarmı üretmez. Bu sürede giriş A sensörünün takılı kalması algılanmaz; araç geri çekilince veya yer açılınca sayaç yeniden çalışır.

## Zamanlama (100 MHz saat için)

| Parametre | Varsayılan | Süre | Testbench'te |
| --- | --- | --- | --- |
| `ZAMAN_ASIMI_CEVRIM` | 2 000 000 000 | 20 s | 24 çevrim (birim testlerde 8) |
| `ALARM_TUTMA_CEVRIM` | 50 000 000 | 0,5 s | 8 çevrim |

Zaman aşımı, A'nın tetiklenmesinden iki sensörün boşalmasına kadar bütün geçişi ölçer; bariyerin açılması ve aracın yavaş geçişi bu sürenin içinde kalmalıdır. Alarm çıkışı, son alarm olayından sonra `ALARM_TUTMA_CEVRIM - 1` çevrim daha aktif kalır.

## Görsel simülatör

**[Simülatörü tarayıcıda açın](https://ardabayandir.github.io/otopark-kontrol-vhdl/simulasyon/otopark_simulasyonu.html)**. Kurulum gerektirmez. İnternetsiz kullanmak için `simulasyon/otopark_simulasyonu.html` dosyasını indirip açın.

- Solda kuşbakışı otopark: araçlar, bariyerler, sensörler ve FSM durumları. 13 hazır senaryo vardır; araç, acil durum, reset ve takılı sensör elle de denenebilir.
- Sağda iki görünüm: **Harita**, aracın hangi modülden hangisine geçtiğini gösterir. **Kod**, o çevrimde çalışan VHDL satırlarını gösterir.
- **Kodda geri / Kodda ileri** (← / → tuşları) kod adımları arasında gezdirir.

Simülatör VHDL'i doğrudan çalıştırmaz; tasarımın saat çevrimi düzeyinde JavaScript karşılığını kullanır. Zaman aşımı 60, alarm tutma 20 çevrime kısaltılmıştır. Araç hareketi ve bariyer kolu yalnızca görseldir. VHDL dosyaları değişirse simülatörün de güncellenmesi gerekir.

## Simülasyon

### GHDL

```sh
mkdir -p build
ghdl -a --std=08 --workdir=build otopark_pkg.vhd sensor_gecis_fsm.vhd kapi_fsm.vhd otopark.vhd tb_sensor_gecis_fsm.vhd tb_kapi_fsm.vhd tb_otopark.vhd
ghdl -r --std=08 --workdir=build tb_sensor_gecis_fsm --assert-level=error
ghdl -r --std=08 --workdir=build tb_kapi_fsm --assert-level=error
ghdl -r --std=08 --workdir=build tb_otopark --assert-level=error --wave=build/otopark.ghw
ghdl -r --std=08 --workdir=build tb_otopark -gKAT_SAYISI=2 -gKAT_KAPASITESI=2 --assert-level=error
ghdl -r --std=08 --workdir=build tb_otopark -gKAT_SAYISI=1 -gKAT_KAPASITESI=1 --assert-level=error
ghdl --synth --std=08 --workdir=build otopark > build/otopark_sentez.vhd
```

`build/otopark.ghw` dosyası GTKWave ile açılabilir. VCD için `--vcd=build/otopark.vcd` kullanılabilir.

### EDA Playground

`Otopark_Tek_Dosya.vhd` içindeki `DESIGN BOLUMU` kısmını Design paneline, `TESTBENCH BOLUMU` kısmını Testbench paneline yapıştırın. Dil: VHDL, derleme seçeneği: `-2008`, top entity: `tb_otopark`. Başarılı çalıştırmanın son mesajı `Otopark testlerinin tamami basarili.` olur. Birim testleri için top entity olarak `tb_sensor_gecis_fsm` veya `tb_kapi_fsm` seçilebilir. Tek dosyayı ve ayrı dosyaları aynı derlemeye eklemeyin.

Her testbench başarılı olduğunda `... testlerinin tamami basarili.` mesajı verir; bir kontrol başarısız olursa `severity failure` ile durur.
