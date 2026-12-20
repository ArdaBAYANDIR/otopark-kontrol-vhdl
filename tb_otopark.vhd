library ieee;
use ieee.std_logic_1164.all;
use std.env.finish;
use work.otopark_pkg.all;

entity tb_otopark is
    generic (
        KAT_SAYISI : positive := 3;
        KAT_KAPASITESI : positive := 10
    );
end entity;

architecture sim of tb_otopark is
    constant SAAT_PERIYODU : time := 10 ns;
    constant ZAMAN_ASIMI : positive := 24;
    constant KAPASITE : positive := KAT_SAYISI * KAT_KAPASITESI;

    signal clk : std_logic := '0';
    signal reset : std_logic := '1';
    signal acil : std_logic := '0';
    signal giris_ab, cikis_ab : std_logic_vector(1 downto 0) := "00";
    signal kat_a, kat_b : std_logic_vector(1 to KAT_SAYISI) := (others => '0');
    signal giris_acik, cikis_acik, red, alarm : std_logic;
    signal toplam : natural range 0 to 2 * KAPASITE;
    signal atama : natural range 0 to KAT_SAYISI;
    signal yuzde : natural range 0 to 100;
    signal katlar : kat_sayaclari_t(1 to KAT_SAYISI);
    signal seviye : std_logic_vector(1 downto 0);
    signal alarm_cevrimi : natural := 0;
begin
    clk <= not clk after SAAT_PERIYODU / 2;

    dut : entity work.otopark(rtl)
        generic map (
            KAT_SAYISI => KAT_SAYISI, KAT_KAPASITESI => KAT_KAPASITESI,
            ZAMAN_ASIMI_CEVRIM => ZAMAN_ASIMI, ALARM_TUTMA_CEVRIM => 8
        )
        port map (
            clk => clk, reset => reset, acil_durum => acil,
            giris_a => giris_ab(1), giris_b => giris_ab(0),
            cikis_a => cikis_ab(1), cikis_b => cikis_ab(0),
            kat_a => kat_a, kat_b => kat_b,
            giris_bariyer_acik => giris_acik, cikis_bariyer_acik => cikis_acik,
            giris_reddedildi => red, toplam_arac => toplam, kat_arac => katlar,
            doluluk_yuzde => yuzde, doluluk_seviye => seviye,
            atanan_kat => atama, alarm => alarm
        );

    process (clk)
    begin
        if rising_edge(clk) and alarm = '1' then
            alarm_cevrimi <= alarm_cevrimi + 1;
        end if;
    end process;

    process
        procedure adim (
            constant g, c : std_logic_vector(1 downto 0) := "00";
            constant kat : positive := 1;
            constant k : std_logic_vector(1 downto 0) := "00";
            constant cevrim : positive := 5
        ) is
            variable yeni_a, yeni_b : std_logic_vector(1 to KAT_SAYISI);
        begin
            wait until falling_edge(clk);
            giris_ab <= g;
            cikis_ab <= c;
            yeni_a := (others => '0');
            yeni_b := (others => '0');
            yeni_a(kat) := k(1);
            yeni_b(kat) := k(0);
            kat_a <= yeni_a;
            kat_b <= yeni_b;
            wait for cevrim * SAAT_PERIYODU;
        end procedure;

        procedure toplam_kontrol (constant beklenen : natural) is
            variable beklenen_yuzde : natural;
            variable beklenen_seviye : std_logic_vector(1 downto 0);
        begin
            assert toplam = beklenen
                report "Toplam beklenen degerde degil: " & natural'image(beklenen) severity failure;
            if beklenen >= KAPASITE then
                beklenen_yuzde := 100;
                beklenen_seviye := "11";
            else
                beklenen_yuzde := beklenen * 100 / KAPASITE;
                if beklenen_yuzde >= 80 then
                    beklenen_seviye := "10";
                elsif beklenen_yuzde >= 50 then
                    beklenen_seviye := "01";
                else
                    beklenen_seviye := "00";
                end if;
            end if;
            assert yuzde = beklenen_yuzde and seviye = beklenen_seviye
                report "Doluluk yuzdesi veya seviyesi hatali" severity failure;
        end procedure;

        procedure giris_yap (
            constant beklenen_kat : positive;
            constant onceki_toplam : natural;
            constant son_yer : boolean := false
        ) is
        begin
            adim(g => "10");
            assert giris_acik = '1' and atama = beklenen_kat and red = '0'
                report "Giris izin veya atama hatasi: kat " & positive'image(beklenen_kat)
                severity failure;
            toplam_kontrol(onceki_toplam);
            adim(g => "11");
            assert giris_acik = '1' and atama = beklenen_kat severity failure;
            adim(g => "01");
            assert giris_acik = '1' severity failure;
            if son_yer then
                adim(cevrim => 1);
                adim(g => "10");
                toplam_kontrol(onceki_toplam + 1);
                assert giris_acik = '0' and red = '1' and atama = 0
                    report "Son yer dolduktan hemen sonra girise izin verildi" severity failure;
            end if;
            adim;
            toplam_kontrol(onceki_toplam + 1);
            assert giris_acik = '0' and atama = 0 severity failure;
        end procedure;

        procedure rampadan_gec (constant kat : positive; constant yukari : boolean) is
        begin
            if yukari then
                adim(kat => kat, k => "10");
                adim(kat => kat, k => "11");
                adim(kat => kat, k => "01");
            else
                adim(kat => kat, k => "01");
                adim(kat => kat, k => "11");
                adim(kat => kat, k => "10");
            end if;
            adim;
        end procedure;

        procedure cikis_yap is
        begin
            adim(c => "10");
            assert cikis_acik = '1' report "Cikis bariyeri acilmadi" severity failure;
            adim(c => "11");
            assert cikis_acik = '1' severity failure;
            adim(c => "01");
            assert cikis_acik = '1' severity failure;
            adim;
            assert cikis_acik = '0' severity failure;
        end procedure;

        variable kat_no : positive;
        variable onceki_alarm : natural;
    begin
        adim;
        reset <= '0';
        toplam_kontrol(0);

        report "Rampaya ugramadan cikis ve yeniden kabul";
        for arac in 1 to KAPASITE + 1 loop
            giris_yap(1, 0);
            cikis_yap;
            toplam_kontrol(0);
        end loop;

        if KAT_SAYISI > 1 then
            report "Atanandan farkli kata park etme";
            giris_yap(1, 0);
            rampadan_gec(2, true);
            assert katlar(1) = 0 and katlar(2) = 1 severity failure;
            giris_yap(1, 1);
            cikis_yap;
            rampadan_gec(2, false);
            cikis_yap;
            toplam_kontrol(0);

            report "Iki rezervasyondan biri iptal edilince digeri korunur";
            giris_yap(1, 0);
            giris_yap(2, 1);
            cikis_yap;
            giris_yap(2, 1);
            cikis_yap;
            cikis_yap;
            toplam_kontrol(0);
        end if;
        assert alarm_cevrimi = 0 report "Rezervasyon testinde alarm" severity failure;

        if KAT_SAYISI = 1 then
            for arac in 1 to KAPASITE loop
                giris_yap(1, arac - 1, son_yer => arac = KAPASITE);
                rampadan_gec(1, true);
                assert katlar(1) = arac severity failure;
            end loop;
            for arac in KAPASITE downto 1 loop
                rampadan_gec(1, false);
                cikis_yap;
                toplam_kontrol(arac - 1);
                assert katlar(1) = arac - 1 severity failure;
            end loop;
            assert alarm_cevrimi = 0 severity failure;
            report "Tek kat testi basarili.";
            finish;
            wait;
        end if;

        report "Baslangic: vazgecme, esik ve kat rezervasyonu testleri";
        adim(g => "10");
        assert atama = 1 and giris_acik = '1' severity failure;
        adim;
        toplam_kontrol(0);
        assert atama = 0 and giris_acik = '0' severity failure;

        giris_yap(1, 0);
        assert katlar(1) = 0 report "Rampaya gelmeyen arac kat sayacina yazildi" severity failure;
        giris_yap(2, 1);
        rampadan_gec(1, true);
        rampadan_gec(2, true);
        assert katlar(1) = 1 and katlar(2) = 1 severity failure;
        toplam_kontrol(2);

        for arac in 3 to KAPASITE loop
            kat_no := (arac - 1) mod KAT_SAYISI + 1;
            giris_yap(kat_no, arac - 1, son_yer => arac = KAPASITE);
            rampadan_gec(kat_no, true);
            assert katlar(kat_no) = (arac - 1) / KAT_SAYISI + 1
                report "Dolum esnasinda kat sayaci yanlis" severity failure;
            toplam_kontrol(arac);
        end loop;
        for i in katlar'range loop
            assert katlar(i) = KAT_KAPASITESI severity failure;
        end loop;
        assert alarm_cevrimi = 0 report "Normal islemlerde alarm olustu" severity failure;

        report "Baslangic: dolu otopark, ret ve acil durum testleri";
        adim(g => "10");
        assert red = '1' and giris_acik = '0' and atama = 0 severity failure;
        toplam_kontrol(KAPASITE);
        acil <= '1';
        adim(g => "11");
        assert giris_acik = '1' and cikis_acik = '1' and red = '0' severity failure;
        acil <= '0';
        adim(g => "01");
        assert giris_acik = '1' and cikis_acik = '0' severity failure;
        adim;
        toplam_kontrol(KAPASITE + 1);
        assert giris_acik = '0' and alarm = '1' severity failure;
        cikis_yap;
        toplam_kontrol(KAPASITE);
        adim(cevrim => 8);
        assert alarm = '0' severity failure;

        report "Baslangic: kat cikisi ve eszamanli kapi gecisleri";
        rampadan_gec(1, false);
        rampadan_gec(2, false);
        assert katlar(1) = KAT_KAPASITESI - 1 and katlar(2) = KAT_KAPASITESI - 1
            severity failure;
        toplam_kontrol(KAPASITE);
        cikis_yap;
        toplam_kontrol(KAPASITE - 1);
        onceki_alarm := alarm_cevrimi;
        adim(g => "10", c => "10");
        assert atama = 1 and giris_acik = '1' and cikis_acik = '1' severity failure;
        adim(g => "11", c => "11");
        adim(g => "01", c => "01");
        adim;
        toplam_kontrol(KAPASITE - 1);
        assert giris_acik = '0' and cikis_acik = '0' and alarm_cevrimi = onceki_alarm
            severity failure;
        rampadan_gec(1, true);
        assert katlar(1) = KAT_KAPASITESI severity failure;

        report "Baslangic: rampa zaman asimi, ters yon ve alt sinir";
        adim(k => "10");
        wait for (ZAMAN_ASIMI + 3) * SAAT_PERIYODU;
        assert alarm = '1' and katlar(1) = KAT_KAPASITESI severity failure;
        adim;
        assert alarm = '1' report "Alarm erken sondu" severity failure;
        adim;
        assert alarm = '0' severity failure;
        rampadan_gec(1, false);
        onceki_alarm := alarm_cevrimi;
        adim(g => "01");
        adim(g => "11");
        adim(g => "10");
        adim;
        toplam_kontrol(KAPASITE - 2);
        assert alarm = '1' severity failure;
        adim(cevrim => 10);
        assert alarm = '0' and alarm_cevrimi = onceki_alarm + 8
            report "Ters yon alarm suresi hatali" severity failure;

        reset <= '1';
        adim;
        reset <= '0';
        onceki_alarm := alarm_cevrimi;
        cikis_yap;
        toplam_kontrol(0);
        assert alarm_cevrimi > onceki_alarm severity failure;

        report "Giris zaman asimindan sonra tam gecis ve vazgecme";
        adim(cevrim => 12);
        adim(g => "10", cevrim => ZAMAN_ASIMI + 10);
        assert alarm = '1' and giris_acik = '1' and atama = 1 severity failure;
        toplam_kontrol(0);
        adim(g => "11");
        adim(g => "01");
        adim;
        toplam_kontrol(1);
        adim(cevrim => 12);
        assert alarm = '0' and giris_acik = '0' severity failure;
        toplam_kontrol(1);
        cikis_yap;
        adim(g => "10", cevrim => ZAMAN_ASIMI + 10);
        assert alarm = '1' and giris_acik = '1' severity failure;
        adim(cevrim => 15);
        toplam_kontrol(0);
        assert alarm = '0' and atama = 0 and giris_acik = '0' severity failure;

        acil <= '1';
        wait for 1 ns;
        assert giris_acik = '1' and cikis_acik = '1' severity failure;
        acil <= '0';
        wait for 1 ns;
        assert giris_acik = '1' and cikis_acik = '1' severity failure;
        adim;
        assert giris_acik = '0' and cikis_acik = '0' severity failure;

        report "Baslangic: dolu otoparkta bekleyen aracin kabulu";
        for arac in 1 to KAPASITE loop
            kat_no := (arac - 1) mod KAT_SAYISI + 1;
            giris_yap(kat_no, arac - 1, son_yer => arac = KAPASITE);
        end loop;
        onceki_alarm := alarm_cevrimi;
        adim(g => "10");
        assert red = '1' and giris_acik = '0' and atama = 0 severity failure;
        toplam_kontrol(KAPASITE);
        adim(g => "10", cevrim => ZAMAN_ASIMI + 5);
        assert red = '1' and alarm = '0' severity failure;
        adim(g => "10", c => "10");
        assert red = '1' and giris_acik = '0' and cikis_acik = '1' severity failure;
        adim(g => "10", c => "11");
        adim(g => "10", c => "01");
        adim(g => "10");
        toplam_kontrol(KAPASITE - 1);
        assert red = '0' and giris_acik = '1' and atama = KAT_SAYISI
            report "Yer acilinca bekleyen araca izin verilmedi" severity failure;
        adim(g => "11");
        adim(g => "01");
        adim;
        toplam_kontrol(KAPASITE);
        assert giris_acik = '0' and cikis_acik = '0' and alarm_cevrimi = onceki_alarm
            report "Bekleyen aracin kabulunde alarm veya bariyer hatasi" severity failure;

        report "Otopark testlerinin tamami basarili.";
        finish;
        wait;
    end process;
end architecture;
