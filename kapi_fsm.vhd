library ieee;
use ieee.std_logic_1164.all;

-- Giris FSM'i ve Cikis FSM'i bu ortak modulun iki ornegidir (otopark.vhd).
-- Cikis orneginde gecis_serbest sabit '1' baglandigi icin RED_BEKLE
-- durumuna hic girilmez. Cikis FSM'i KAPALI, GECIS_BEKLE ve ACIL_ACIK
-- durumlarindan olusur.
entity kapi_fsm is
    generic (
        ZAMAN_ASIMI_CEVRIM : positive := 1000
    );
    port (
        clk              : in  std_logic;
        reset            : in  std_logic;
        sensor_a         : in  std_logic;
        sensor_b         : in  std_logic;
        gecis_serbest    : in  std_logic;
        acil_durum       : in  std_logic;
        bariyer_acik     : out std_logic;
        gecis_izni       : out std_logic;
        talep_reddedildi : out std_logic;
        ileri_gecis      : out std_logic;
        ters_gecis       : out std_logic;
        gecis_suruyor    : out std_logic;
        alarm            : out std_logic
    );
end entity;

architecture rtl of kapi_fsm is
    type durum_t is (KAPALI, GECIS_BEKLE, RED_BEKLE, ACIL_ACIK);

    signal durum : durum_t;
    signal gecis_aktif, sensor_alarm : std_logic;
    signal ileri, ters : std_logic;
    signal bariyer_acik_i, bolge_bos, yalniz_a : std_logic;
    signal gecis_aninda_acik : std_logic;
    signal red_bekleniyor : std_logic;
begin
    algilayici : entity work.sensor_gecis_fsm(rtl)
        generic map (
            ZAMAN_ASIMI_CEVRIM => ZAMAN_ASIMI_CEVRIM
        )
        port map (
            clk          => clk,
            reset        => reset,
            sensor_a     => sensor_a,
            sensor_b     => sensor_b,
            sure_durdur  => red_bekleniyor,
            a_b_gecis    => ileri,
            b_a_gecis    => ters,
            gecis_aktif  => gecis_aktif,
            sensor_alarm => sensor_alarm
        );

    bolge_bos <= '1' when sensor_a = '0' and sensor_b = '0' else '0';
    yalniz_a  <= '1' when sensor_a = '1' and sensor_b = '0' else '0';
    -- Reddedilen arac yer acilmasini beklerken zaman asimi alarmi uretilmez.
    red_bekleniyor <= '1' when durum = RED_BEKLE else '0';
    bariyer_acik_i <= '1' when acil_durum = '1' or
                               durum = GECIS_BEKLE or durum = ACIL_ACIK else '0';
    bariyer_acik <= bariyer_acik_i;
    talep_reddedildi <= '1' when durum = RED_BEKLE and acil_durum = '0' else '0';
    ileri_gecis <= ileri;
    ters_gecis <= ters;
    gecis_suruyor <= gecis_aktif;
    alarm <= sensor_alarm or ters or (ileri and not gecis_aninda_acik);

    process (clk)
    begin
        if rising_edge(clk) then
            gecis_izni <= '0';
            gecis_aninda_acik <= bariyer_acik_i;

            if acil_durum = '1' then
                durum <= ACIL_ACIK;
            elsif reset = '1' then
                if bariyer_acik_i = '1' and bolge_bos = '0' then
                    durum <= ACIL_ACIK;
                else
                    durum <= KAPALI;
                end if;
            else
                case durum is
                    when KAPALI =>
                        if yalniz_a = '1' and gecis_aktif = '0' then
                            if gecis_serbest = '1' then
                                durum <= GECIS_BEKLE;
                                gecis_izni <= '1';
                            else
                                durum <= RED_BEKLE;
                            end if;
                        end if;

                    when RED_BEKLE =>
                        if bolge_bos = '1' then
                            durum <= KAPALI;
                        elsif yalniz_a = '1' and gecis_serbest = '1' then
                            durum <= GECIS_BEKLE;
                            gecis_izni <= '1';
                        end if;

                    when GECIS_BEKLE | ACIL_ACIK =>
                        if bolge_bos = '1' then
                            durum <= KAPALI;
                        end if;
                end case;
            end if;
        end if;
    end process;
end architecture;
