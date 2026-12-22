library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ps2_receiver is
    generic (
        -- Qua so chu ky clk nay khong co canh xuong PS/2 thi bo khung dang nhan.
        -- 5000 chu ky = 200 us o 25 MHz.
        IDLE_TIMEOUT_CYCLES : positive := 5000
    );
    Port (
        clk        : in  STD_LOGIC;
        rst        : in  STD_LOGIC;

        ps2_clk_in : in  STD_LOGIC;
        ps2_data   : in  STD_LOGIC;

        data_out   : out STD_LOGIC_VECTOR(7 downto 0);
        data_valid : out STD_LOGIC
    );
end ps2_receiver;

architecture Behavioral of ps2_receiver is

    signal ps2_clk_sync0  : STD_LOGIC := '1';
    signal ps2_clk_sync1  : STD_LOGIC := '1';
    signal ps2_clk_filt   : STD_LOGIC := '1';
    signal ps2_clk_prev   : STD_LOGIC := '1';
    signal ps2_clk_cnt    : integer range 0 to 7 := 0;

    signal ps2_data_sync0 : STD_LOGIC := '1';
    signal ps2_data_sync1 : STD_LOGIC := '1';
    signal ps2_data_filt  : STD_LOGIC := '1';
    signal ps2_data_cnt   : integer range 0 to 7 := 0;

    signal bit_count : integer range 0 to 10 := 0;
    signal shift_reg : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');

    signal parity_accum : STD_LOGIC := '0';
    signal parity_bit   : STD_LOGIC := '0';

    signal idle_cnt : integer range 0 to IDLE_TIMEOUT_CYCLES := 0;

begin

    process(clk)
    begin
        if rising_edge(clk) then

            if rst = '0' then

                ps2_clk_sync0  <= '1';
                ps2_clk_sync1  <= '1';
                ps2_clk_filt   <= '1';
                ps2_clk_prev   <= '1';
                ps2_clk_cnt    <= 0;

                ps2_data_sync0 <= '1';
                ps2_data_sync1 <= '1';
                ps2_data_filt  <= '1';
                ps2_data_cnt   <= 0;

                bit_count <= 0;
                shift_reg <= (others => '0');

                parity_accum <= '0';
                parity_bit   <= '0';

                idle_cnt <= 0;

                data_out   <= (others => '0');
                data_valid <= '0';

            else

                -- Dong bo va loc glitch 8 chu ky 25 MHz (320 ns) cho clock & data
                ps2_clk_sync0  <= ps2_clk_in;
                ps2_clk_sync1  <= ps2_clk_sync0;
                ps2_clk_prev   <= ps2_clk_filt;

                if ps2_clk_sync1 = ps2_clk_filt then
                    ps2_clk_cnt <= 0;
                elsif ps2_clk_cnt = 7 then
                    ps2_clk_filt <= ps2_clk_sync1;
                    ps2_clk_cnt  <= 0;
                else
                    ps2_clk_cnt <= ps2_clk_cnt + 1;
                end if;

                ps2_data_sync0 <= ps2_data;
                ps2_data_sync1 <= ps2_data_sync0;

                if ps2_data_sync1 = ps2_data_filt then
                    ps2_data_cnt <= 0;
                elsif ps2_data_cnt = 7 then
                    ps2_data_filt <= ps2_data_sync1;
                    ps2_data_cnt  <= 0;
                else
                    ps2_data_cnt <= ps2_data_cnt + 1;
                end if;

                data_valid <= '0';

                if (ps2_clk_prev = '1') and
                   (ps2_clk_filt = '0') then

                    idle_cnt <= 0;

                    case bit_count is

                        when 0 =>
                            if ps2_data_filt = '0' then
                                bit_count <= 1;
                                parity_accum <= '0';
                            else
                                bit_count <= 0;
                            end if;

                        when 1 to 8 =>
                            shift_reg(bit_count - 1) <= ps2_data_filt;
                            parity_accum <= parity_accum xor ps2_data_filt;
                            bit_count <= bit_count + 1;

                        when 9 =>
                            parity_bit <= ps2_data_filt;
                            bit_count <= 10;

                        when 10 =>
                            if (ps2_data_filt = '1') and
                               ((parity_accum xor parity_bit) = '1') then
                                data_out   <= shift_reg;
                                data_valid <= '1';
                            end if;

                            bit_count <= 0;
                            parity_accum <= '0';

                    end case;

                else

                    -- Dang giua khung ma clock PS/2 im lang qua lau: bo khung
                    if bit_count /= 0 then
                        if idle_cnt >= IDLE_TIMEOUT_CYCLES - 1 then
                            bit_count    <= 0;
                            parity_accum <= '0';
                            idle_cnt     <= 0;
                        else
                            idle_cnt <= idle_cnt + 1;
                        end if;
                    else
                        idle_cnt <= 0;
                    end if;

                end if;

            end if;
        end if;
    end process;

end Behavioral;