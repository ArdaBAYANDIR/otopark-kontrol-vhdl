library ieee;
use ieee.std_logic_1164.all;

entity sensor_gecis_fsm is
    generic (
        ZAMAN_ASIMI_CEVRIM : positive := 1000
    );
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        sensor_a     : in  std_logic;
        sensor_b     : in  std_logic;
        -- '1' iken zaman asimi sayaci sifirda tutulur. Kapi FSM'i, otopark
        -- dolu oldugu icin bekleyen araci arizali sensor sanmamak icin kullanir.
        sure_durdur  : in  std_logic := '0';
        a_b_gecis    : out std_logic;
        b_a_gecis    : out std_logic;
        gecis_aktif  : out std_logic;
        sensor_alarm : out std_logic
    );
end entity;

architecture rtl of sensor_gecis_fsm is
    type durum_t is (
        BEKLE, A_ILK, IKISI_A_ILK, B_SON,
        B_ILK, IKISI_B_ILK, A_SON, HATA_BEKLE
    );

    signal durum : durum_t;
    signal ab : std_logic_vector(1 downto 0);
    signal sure_doldu : std_logic;
    signal belirsiz_hareket : std_logic;
    signal gecen_cevrim : natural range 0 to ZAMAN_ASIMI_CEVRIM - 1;
begin
    ab <= sensor_a & sensor_b;
    gecis_aktif <= '0' when durum = BEKLE else '1';
    sensor_alarm <= '1' when durum = HATA_BEKLE or sure_doldu = '1' or
                             belirsiz_hareket = '1' else '0';

    process (clk)
    begin
        if rising_edge(clk) then
            a_b_gecis <= '0';
            b_a_gecis <= '0';
            belirsiz_hareket <= '0';

            if reset = '1' then
                durum <= BEKLE;
                gecen_cevrim <= 0;
                sure_doldu <= '0';
            else
                -- Sure asimi yon bilgisini silmez. Sayac sinirda durur.
                -- Yalnizca gecersiz bir sira HATA_BEKLE durumuna yol acar.
                if durum = BEKLE or durum = HATA_BEKLE or ab = "00" or
                   sure_durdur = '1' then
                    gecen_cevrim <= 0;
                    sure_doldu <= '0';
                elsif gecen_cevrim = ZAMAN_ASIMI_CEVRIM - 1 then
                    sure_doldu <= '1';
                else
                    gecen_cevrim <= gecen_cevrim + 1;
                end if;

                case durum is
                    when BEKLE =>
                        case ab is
                            when "00" => null;
                            when "10" => durum <= A_ILK;
                            when "01" => durum <= B_ILK;
                            when others => durum <= HATA_BEKLE;
                        end case;

                    when A_ILK =>
                        case ab is
                            when "00" => durum <= BEKLE;
                            when "10" => null;
                            when "11" => durum <= IKISI_A_ILK;
                            when others => durum <= HATA_BEKLE;
                        end case;

                    when IKISI_A_ILK =>
                        case ab is
                            when "10" => durum <= A_ILK;
                            when "11" => null;
                            when "01" => durum <= B_SON;
                            when others => durum <= HATA_BEKLE;
                        end case;

                    when B_SON =>
                        case ab is
                            when "00" =>
                                durum <= BEKLE;
                                a_b_gecis <= '1';
                            when "01" => null;
                            when "11" =>
                                -- Arac geri dondu ya da arkadaki arac A'ya geldi
                                -- (takip eden arac). Ikisi sensorle ayirt edilemez.
                                -- Sayim degismez, kisa bir alarm uretilir.
                                durum <= IKISI_A_ILK;
                                belirsiz_hareket <= '1';
                            when others => durum <= HATA_BEKLE;
                        end case;

                    when B_ILK =>
                        case ab is
                            when "00" => durum <= BEKLE;
                            when "01" => null;
                            when "11" => durum <= IKISI_B_ILK;
                            when others => durum <= HATA_BEKLE;
                        end case;

                    when IKISI_B_ILK =>
                        case ab is
                            when "01" => durum <= B_ILK;
                            when "11" => null;
                            when "10" => durum <= A_SON;
                            when others => durum <= HATA_BEKLE;
                        end case;

                    when A_SON =>
                        case ab is
                            when "00" =>
                                durum <= BEKLE;
                                b_a_gecis <= '1';
                            when "10" => null;
                            when "11" =>
                                durum <= IKISI_B_ILK;
                                belirsiz_hareket <= '1';
                            when others => durum <= HATA_BEKLE;
                        end case;

                    when HATA_BEKLE =>
                        if ab = "00" then
                            durum <= BEKLE;
                        end if;
                end case;
            end if;
        end if;
    end process;
end architecture;
