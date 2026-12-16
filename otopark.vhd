library ieee;
use ieee.std_logic_1164.all;
use work.otopark_pkg.all;

entity otopark is
    generic (
        KAT_SAYISI          : positive := 3;
        KAT_KAPASITESI      : positive := 10;
        -- 100 MHz saatte 20 saniye. Bariyerin acilmasi ve aracin yavas
        -- gecisi bu surenin icinde kalir. Sure dolarsa sensor alarmi verilir.
        ZAMAN_ASIMI_CEVRIM  : positive := 2_000_000_000;
        ALARM_TUTMA_CEVRIM : positive := 50_000_000
    );
    port (
        clk, reset, acil_durum    : in  std_logic;
        giris_a, giris_b           : in  std_logic;
        cikis_a, cikis_b           : in  std_logic;
        kat_a, kat_b               : in  std_logic_vector(1 to KAT_SAYISI);
        giris_bariyer_acik         : out std_logic;
        cikis_bariyer_acik         : out std_logic;
        giris_reddedildi           : out std_logic;
        toplam_arac                : out natural range 0 to 2 * KAT_SAYISI * KAT_KAPASITESI;
        kat_arac                   : out kat_sayaclari_t(1 to KAT_SAYISI);
        doluluk_yuzde              : out natural range 0 to 100;
        doluluk_seviye             : out std_logic_vector(1 downto 0);
        atanan_kat                 : out natural range 0 to KAT_SAYISI;
        alarm                      : out std_logic
    );
end entity;

architecture rtl of otopark is
    constant TOPLAM_KAPASITE : positive := KAT_SAYISI * KAT_KAPASITESI;
    -- Acil durumda kapasite asilabilir. Sayac bu ust sinirda doyuma ulasir.
    constant SAYAC_UST : positive := 2 * TOPLAM_KAPASITE;
    subtype kat_t is natural range 0 to KAT_SAYISI;
    subtype toplam_t is natural range 0 to SAYAC_UST;
    type kapasite_dizisi_t is array (1 to KAT_SAYISI) of natural range 0 to KAT_KAPASITESI;

    signal reset_meta, reset_sync : std_logic := '1';
    -- acil_sync: aninda kurulur, iki saat kenarinda birakilir (bariyer icin).
    -- acil_fsm : acil_sync'in iki kademeli senkron kopyasi (FSM'ler icin).
    signal acil_meta, acil_sync : std_logic := '0';
    signal acil_fsm_meta, acil_fsm : std_logic := '0';
    signal acil_bariyer : std_logic;
    signal giris_bariyer_fsm, cikis_bariyer_fsm, giris_red_fsm : std_logic;
    signal alarm_kaynagi : std_logic;
    signal kalan_alarm : natural range 0 to ALARM_TUTMA_CEVRIM - 1;
    signal giris_meta, giris_ab, cikis_meta, cikis_ab : std_logic_vector(1 downto 0) := (others => '0');
    signal kat_a_meta, kat_a_sync : std_logic_vector(1 to KAT_SAYISI) := (others => '0');
    signal kat_b_meta, kat_b_sync : std_logic_vector(1 to KAT_SAYISI) := (others => '0');
    signal giris_ileri, giris_ters, cikis_ileri, cikis_ters : std_logic;
    signal giris_suruyor, giris_izni, giris_serbest : std_logic;
    signal giris_alarm, cikis_alarm : std_logic;
    signal kata_giris, kattan_cikis, kat_alarm : std_logic_vector(1 to KAT_SAYISI);

    signal toplam, yeni_toplam : toplam_t;
    signal katlar, yeni_katlar, bekleyen, yeni_bekleyen : kapasite_dizisi_t;
    signal aday_kat, orneklenen_aday, aktif_atama : kat_t;
    signal hesap_alarm, sayac_alarm : std_logic;
    signal yuzde : natural range 0 to 100;
begin
    assert SAYAC_UST <= integer'high / 100
        report "Yuzde hesabi icin toplam kapasite cok buyuk" severity failure;

    process (clk, acil_durum)
    begin
        if acil_durum = '1' then
            acil_meta <= '1';
            acil_sync <= '1';
        elsif rising_edge(clk) then
            acil_meta <= '0';
            acil_sync <= acil_meta;
        end if;
    end process;

    process (clk)
    begin
        if rising_edge(clk) then
            acil_fsm_meta <= acil_sync;
            acil_fsm <= acil_fsm_meta;
        end if;
    end process;

    -- acil_sync dustugunde acil_fsm zaten '1' oldugu icin bariyer
    -- komutunda bosluk olusmaz. Sonra FSM'ler ACIL_ACIK durumunu tutar.
    acil_bariyer <= acil_sync or acil_fsm;

    process (clk)
    begin
        if rising_edge(clk) then
            reset_meta <= reset;
            reset_sync <= reset_meta;
            giris_meta <= giris_a & giris_b;
            giris_ab <= giris_meta;
            cikis_meta <= cikis_a & cikis_b;
            cikis_ab <= cikis_meta;
            kat_a_meta <= kat_a;
            kat_a_sync <= kat_a_meta;
            kat_b_meta <= kat_b;
            kat_b_sync <= kat_b_meta;
        end if;
    end process;

    -- Giris FSM'i
    giris : entity work.kapi_fsm(rtl)
        generic map (ZAMAN_ASIMI_CEVRIM => ZAMAN_ASIMI_CEVRIM)
        port map (
            clk => clk, reset => reset_sync, acil_durum => acil_fsm,
            sensor_a => giris_ab(1), sensor_b => giris_ab(0), gecis_serbest => giris_serbest,
            bariyer_acik => giris_bariyer_fsm, gecis_izni => giris_izni,
            talep_reddedildi => giris_red_fsm, ileri_gecis => giris_ileri,
            ters_gecis => giris_ters, gecis_suruyor => giris_suruyor, alarm => giris_alarm
        );

    -- Cikis FSM'i: cikis her zaman serbesttir, RED_BEKLE kullanilmaz.
    cikis : entity work.kapi_fsm(rtl)
        generic map (ZAMAN_ASIMI_CEVRIM => ZAMAN_ASIMI_CEVRIM)
        port map (
            clk => clk, reset => reset_sync, acil_durum => acil_fsm,
            sensor_a => cikis_ab(1), sensor_b => cikis_ab(0), gecis_serbest => '1',
            bariyer_acik => cikis_bariyer_fsm, gecis_izni => open,
            talep_reddedildi => open, ileri_gecis => cikis_ileri,
            ters_gecis => cikis_ters, gecis_suruyor => open, alarm => cikis_alarm
        );

    giris_bariyer_acik <= giris_bariyer_fsm or acil_bariyer;
    cikis_bariyer_acik <= cikis_bariyer_fsm or acil_bariyer;
    giris_reddedildi <= giris_red_fsm and not acil_bariyer;

    -- Kat Gecis FSM'leri
    kat_gecisleri : for i in 1 to KAT_SAYISI generate
        kat_arac(i) <= katlar(i);

        kat_gecis : entity work.sensor_gecis_fsm(rtl)
            generic map (ZAMAN_ASIMI_CEVRIM => ZAMAN_ASIMI_CEVRIM)
            port map (
                clk => clk, reset => reset_sync,
                sensor_a => kat_a_sync(i), sensor_b => kat_b_sync(i),
                sure_durdur => '0',
                a_b_gecis => kata_giris(i), b_a_gecis => kattan_cikis(i),
                gecis_aktif => open, sensor_alarm => kat_alarm(i)
            );
    end generate;

    process (all)
        variable fark : integer range -2 to 2;
        variable sonuc : toplam_t;
        variable kat_sonucu, bekleyen_sonucu : kapasite_dizisi_t;
        variable park_eden : natural range 0 to TOPLAM_KAPASITE;
        variable yoldaki : toplam_t;
        variable bos_yer, en_az, etkin_doluluk : natural range 0 to KAT_KAPASITESI;
        variable aday : kat_t;
        variable uyusmazlik : std_logic;
    begin
        fark := 0;
        kat_sonucu := katlar;
        bekleyen_sonucu := bekleyen;
        uyusmazlik := '0';

        if giris_ileri = '1' then
            fark := fark + 1;
            if aktif_atama /= 0 then
                bekleyen_sonucu(aktif_atama) := bekleyen_sonucu(aktif_atama) + 1;
            end if;
        end if;
        if cikis_ters = '1' then
            fark := fark + 1;
        end if;
        if cikis_ileri = '1' then
            fark := fark - 1;
        end if;
        if giris_ters = '1' then
            fark := fark - 1;
        end if;

        if fark < 0 and toplam < -fark then
            sonuc := 0;
            uyusmazlik := '1';
        elsif fark > 0 and toplam > SAYAC_UST - fark then
            sonuc := SAYAC_UST;
            uyusmazlik := '1';
        else
            sonuc := toplam + fark;
        end if;

        park_eden := 0;
        for i in 1 to KAT_SAYISI loop
            if kata_giris(i) = '1' then
                if katlar(i) < KAT_KAPASITESI then
                    kat_sonucu(i) := katlar(i) + 1;
                    if bekleyen_sonucu(i) > 0 then
                        bekleyen_sonucu(i) := bekleyen_sonucu(i) - 1;
                    end if;
                else
                    uyusmazlik := '1';
                end if;
            elsif kattan_cikis(i) = '1' then
                if katlar(i) > 0 then
                    kat_sonucu(i) := katlar(i) - 1;
                else
                    uyusmazlik := '1';
                end if;
            end if;

            park_eden := park_eden + kat_sonucu(i);
        end loop;

        if park_eden > sonuc then
            uyusmazlik := '1';
            yoldaki := 0;
        else
            yoldaki := sonuc - park_eden;
        end if;

        -- Arac kimligi yok. Rezervasyon sayisi, henuz park etmeyen arac
        -- sayisini asamaz. Fazlalikta kucuk numarali katlar onceliklidir.
        -- Bu kural rampaya ugramadan cikisi ve farkli kata gidisi kapsar.
        aday := 0;
        en_az := KAT_KAPASITESI;
        for i in 1 to KAT_SAYISI loop
            bos_yer := KAT_KAPASITESI - kat_sonucu(i);
            if bekleyen_sonucu(i) > bos_yer then
                bekleyen_sonucu(i) := bos_yer;
            end if;
            if bekleyen_sonucu(i) > yoldaki then
                bekleyen_sonucu(i) := yoldaki;
            end if;
            yoldaki := yoldaki - bekleyen_sonucu(i);

            etkin_doluluk := kat_sonucu(i) + bekleyen_sonucu(i);
            if etkin_doluluk < en_az then
                en_az := etkin_doluluk;
                aday := i;
            end if;
        end loop;

        yeni_toplam <= sonuc;
        yeni_katlar <= kat_sonucu;
        yeni_bekleyen <= bekleyen_sonucu;
        aday_kat <= aday;
        hesap_alarm <= uyusmazlik;

        giris_serbest <= '0';
        if sonuc < TOPLAM_KAPASITE and aday /= 0 then
            giris_serbest <= '1';
        end if;
    end process;

    process (clk)
    begin
        if rising_edge(clk) then
            if reset_sync = '1' then
                toplam <= 0;
                katlar <= (others => 0);
                bekleyen <= (others => 0);
                orneklenen_aday <= 0;
                aktif_atama <= 0;
                sayac_alarm <= '0';
            else
                toplam <= yeni_toplam;
                katlar <= yeni_katlar;
                bekleyen <= yeni_bekleyen;
                orneklenen_aday <= aday_kat;
                sayac_alarm <= hesap_alarm;

                if giris_izni = '1' then
                    aktif_atama <= orneklenen_aday;
                elsif giris_suruyor = '0' then
                    aktif_atama <= 0;
                end if;
            end if;
        end if;
    end process;

    yuzde <= 100 when toplam >= TOPLAM_KAPASITE else (toplam * 100) / TOPLAM_KAPASITE;
    doluluk_yuzde <= yuzde;
    doluluk_seviye <= "11" when yuzde = 100 else
                      "10" when yuzde >= 80 else
                      "01" when yuzde >= 50 else "00";
    toplam_arac <= toplam;
    atanan_kat <= aktif_atama;
    alarm_kaynagi <= '1' when toplam > TOPLAM_KAPASITE else
             giris_alarm or cikis_alarm or (or kat_alarm) or sayac_alarm;

    process (clk)
    begin
        if rising_edge(clk) then
            if reset_sync = '1' then
                kalan_alarm <= 0;
            elsif alarm_kaynagi = '1' then
                kalan_alarm <= ALARM_TUTMA_CEVRIM - 1;
            elsif kalan_alarm > 0 then
                kalan_alarm <= kalan_alarm - 1;
            end if;
        end if;
    end process;
    alarm <= '1' when kalan_alarm > 0 else alarm_kaynagi;
end architecture;
