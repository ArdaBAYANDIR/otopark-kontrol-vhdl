library ieee;
use ieee.std_logic_1164.all;
use std.env.finish;

entity tb_kapi_fsm is
end entity;

architecture sim of tb_kapi_fsm is
    constant SAAT_PERIYODU : time := 10 ns;
    constant ZAMAN_ASIMI : positive := 8;

    signal clk : std_logic := '0';
    signal reset : std_logic := '1';
    signal ab : std_logic_vector(1 downto 0) := "00";
    signal gecis_serbest : std_logic := '1';
    signal acil_durum : std_logic := '0';
    signal bariyer_acik, gecis_izni, talep_reddedildi : std_logic;
    signal ileri_gecis, ters_gecis, alarm : std_logic;
begin
    clk <= not clk after SAAT_PERIYODU / 2;

    dut : entity work.kapi_fsm(rtl)
        generic map (
            ZAMAN_ASIMI_CEVRIM => ZAMAN_ASIMI
        )
        port map (
            clk              => clk,
            reset            => reset,
            sensor_a         => ab(1),
            sensor_b         => ab(0),
            gecis_serbest    => gecis_serbest,
            acil_durum       => acil_durum,
            bariyer_acik     => bariyer_acik,
            gecis_izni       => gecis_izni,
            talep_reddedildi => talep_reddedildi,
            ileri_gecis      => ileri_gecis,
            ters_gecis       => ters_gecis,
            gecis_suruyor    => open,
            alarm            => alarm
        );

    process
        procedure adim (
            constant sensorler       : std_logic_vector(1 downto 0);
            constant beklenen_bariyer : std_logic;
            constant beklenen_izin    : std_logic := '0';
            constant beklenen_red     : std_logic := '0';
            constant beklenen_ileri   : std_logic := '0';
            constant beklenen_ters    : std_logic := '0';
            constant beklenen_alarm   : std_logic := '0'
        ) is
        begin
            wait until falling_edge(clk);
            ab <= sensorler;
            wait until rising_edge(clk);
            wait for 1 ns;

            assert bariyer_acik = beklenen_bariyer
                report "bariyer_acik beklenen degerde degil" severity failure;
            assert gecis_izni = beklenen_izin
                report "gecis_izni beklenen degerde degil" severity failure;
            assert talep_reddedildi = beklenen_red
                report "talep_reddedildi beklenen degerde degil" severity failure;
            assert ileri_gecis = beklenen_ileri
                report "ileri_gecis beklenen degerde degil" severity failure;
            assert ters_gecis = beklenen_ters
                report "ters_gecis beklenen degerde degil" severity failure;
            assert alarm = beklenen_alarm
                report "alarm beklenen degerde degil" severity failure;
        end procedure;
    begin
        adim("00", '0');
        reset <= '0';

        adim("10", '1', beklenen_izin => '1');
        adim("10", '1');
        adim("11", '1');
        adim("01", '1');
        adim("00", '0', beklenen_ileri => '1');

        gecis_serbest <= '0';
        adim("10", '0', beklenen_red => '1');
        gecis_serbest <= '1';
        adim("10", '1', beklenen_izin => '1');
        adim("00", '0');

        gecis_serbest <= '0';
        for i in 1 to ZAMAN_ASIMI + 3 loop
            adim("10", '0', beklenen_red => '1');
        end loop;
        adim("00", '0');
        gecis_serbest <= '1';

        adim("10", '1', beklenen_izin => '1');
        adim("00", '0');

        adim("01", '0');
        adim("11", '0');
        adim("10", '0');
        adim("00", '0', beklenen_ters => '1', beklenen_alarm => '1');
        adim("00", '0');

        gecis_serbest <= '0';
        adim("10", '0', beklenen_red => '1');
        adim("11", '0', beklenen_red => '1');
        adim("01", '0', beklenen_red => '1');
        adim("00", '0', beklenen_ileri => '1', beklenen_alarm => '1');
        adim("00", '0');

        acil_durum <= '1';
        wait for 1 ns;
        assert bariyer_acik = '1'
            report "acil acma saatin kenarini bekledi" severity failure;
        adim("00", '1');
        adim("10", '1');
        adim("11", '1');
        acil_durum <= '0';
        adim("01", '1');
        adim("00", '0', beklenen_ileri => '1');
        adim("00", '0');

        gecis_serbest <= '1';
        adim("10", '1', beklenen_izin => '1');
        for i in 2 to ZAMAN_ASIMI loop
            adim("10", '1');
        end loop;
        adim("10", '1', beklenen_alarm => '1');
        adim("11", '1', beklenen_alarm => '1');
        adim("01", '1', beklenen_alarm => '1');
        adim("00", '0', beklenen_ileri => '1');
        adim("00", '0');

        adim("10", '1', beklenen_izin => '1');
        reset <= '1';
        adim("11", '1');
        adim("00", '0');

        report "Kapi FSM testlerinin tamami basarili." severity note;
        finish;
        wait;
    end process;
end architecture;
