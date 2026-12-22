library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ps2_transmitter is
    generic (
        INHIBIT_CYCLES      : positive := 3500;    -- 140 us o 25 MHz (chuan: >= 100 us)
        IDLE_GUARD_CYCLES   : positive := 1250;    -- 50 us bus ranh truoc khi inhibit
        EDGE_TIMEOUT_CYCLES : positive := 375000
    );
    Port (
        clk          : in  STD_LOGIC;
        rst          : in  STD_LOGIC;

        tx_start     : in  STD_LOGIC;
        tx_data      : in  STD_LOGIC_VECTOR(7 downto 0);

        ps2_clk_in   : in  STD_LOGIC;
        ps2_data     : in  STD_LOGIC;

        ps2_clk_low  : out STD_LOGIC;
        ps2_data_low : out STD_LOGIC;

        busy         : out STD_LOGIC;
        tx_done      : out STD_LOGIC;
        tx_ack       : out STD_LOGIC
    );
end ps2_transmitter;

architecture Behavioral of ps2_transmitter is

    -- Thoi gian giu DATA = 0 truoc khi nha CLK (Request-to-Send setup: 5 us o 25 MHz)
    constant RTS_SETUP_CYCLES : positive := 125;

    type state_type is (
        IDLE,
        WAIT_IDLE,
        INHIBIT,
        RTS_SETUP,

        WAIT_DATA_FALL,
        WAIT_DATA_RISE,

        WAIT_PARITY_FALL,
        WAIT_PARITY_RISE,

        WAIT_STOP_FALL,
        WAIT_STOP_RISE,

        WAIT_ACK_FALL,
        WAIT_ACK_RISE
    );

    signal state : state_type := IDLE;

    -- Dong bo va loc glitch (8 chu ky 25 MHz = 320 ns) tin hieu PS/2
    signal clk_sync0 : STD_LOGIC := '1';
    signal clk_sync1 : STD_LOGIC := '1';
    signal clk_filt  : STD_LOGIC := '1';
    signal clk_prev  : STD_LOGIC := '1';
    signal clk_cnt   : integer range 0 to 7 := 0;

    signal data_sync0 : STD_LOGIC := '1';
    signal data_sync1 : STD_LOGIC := '1';
    signal data_filt  : STD_LOGIC := '1';
    signal data_cnt   : integer range 0 to 7 := 0;

    -- Du lieu truyen
    signal tx_reg       : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');
    signal bit_index    : integer range 0 to 7 := 0;
    signal parity_value : STD_LOGIC := '1';

    -- Bo dem thoi gian
    signal timer     : integer range 0 to EDGE_TIMEOUT_CYCLES := 0;
    signal guard_cnt : integer range 0 to IDLE_GUARD_CYCLES := 0;

    -- Dieu khien open-drain
    signal clk_low_reg  : STD_LOGIC := '0';
    signal data_low_reg : STD_LOGIC := '0';

    -- Xung ket qua
    signal tx_done_reg : STD_LOGIC := '0';
    signal tx_ack_reg  : STD_LOGIC := '0';
    signal ack_seen    : STD_LOGIC := '0';

    -- Tinh parity le
    function odd_parity(
        data : STD_LOGIC_VECTOR(7 downto 0)
    ) return STD_LOGIC is
        variable p : STD_LOGIC := '0';
    begin
        for i in 0 to 7 loop
            p := p xor data(i);
        end loop;

        return not p;
    end function;

begin

    ps2_clk_low  <= clk_low_reg;
    ps2_data_low <= data_low_reg;

    busy    <= '0' when state = IDLE else '1';
    tx_done <= tx_done_reg;
    tx_ack  <= tx_ack_reg;

    process(clk)
    begin
        if rising_edge(clk) then

            if rst = '0' then

                state <= IDLE;

                clk_sync0 <= '1';
                clk_sync1 <= '1';
                clk_filt  <= '1';
                clk_prev  <= '1';
                clk_cnt   <= 0;

                data_sync0 <= '1';
                data_sync1 <= '1';
                data_filt  <= '1';
                data_cnt   <= 0;

                tx_reg       <= (others => '0');
                bit_index    <= 0;
                parity_value <= '1';

                timer     <= 0;
                guard_cnt <= 0;

                clk_low_reg  <= '0';
                data_low_reg <= '0';

                tx_done_reg <= '0';
                tx_ack_reg  <= '0';
                ack_seen    <= '0';

            else

                -- Dong bo va loc glitch 8 chu ky cho hai tin hieu PS/2
                clk_sync0 <= ps2_clk_in;
                clk_sync1 <= clk_sync0;
                clk_prev  <= clk_filt;

                if clk_sync1 = clk_filt then
                    clk_cnt <= 0;
                elsif clk_cnt = 7 then
                    clk_filt <= clk_sync1;
                    clk_cnt  <= 0;
                else
                    clk_cnt <= clk_cnt + 1;
                end if;

                data_sync0 <= ps2_data;
                data_sync1 <= data_sync0;

                if data_sync1 = data_filt then
                    data_cnt <= 0;
                elsif data_cnt = 7 then
                    data_filt <= data_sync1;
                    data_cnt  <= 0;
                else
                    data_cnt <= data_cnt + 1;
                end if;

                -- Mac dinh cac tin hieu ket qua bang 0
                tx_done_reg <= '0';
                tx_ack_reg  <= '0';

                case state is

                    ------------------------------------------------
                    -- Cho lenh moi
                    ------------------------------------------------
                    when IDLE =>

                        clk_low_reg  <= '0';
                        data_low_reg <= '0';
                        timer <= 0;

                        if tx_start = '1' then

                            tx_reg <= tx_data;
                            parity_value <= odd_parity(tx_data);

                            bit_index <= 0;

                            -- Cho bus ranh roi moi inhibit
                            guard_cnt <= 0;
                            state <= WAIT_IDLE;

                        end if;

                    ------------------------------------------------
                    -- Cho bus PS/2 ranh (CLK, DATA deu = 1) du lau
                    -- roi moi inhibit, tranh cat ngang khung chuot.
                    -- Co timeout de khong treo neu bus bi keo thap.
                    ------------------------------------------------
                    when WAIT_IDLE =>

                        if (clk_filt = '1') and (data_filt = '1') and
                           (guard_cnt >= IDLE_GUARD_CYCLES - 1) then

                            clk_low_reg  <= '1';
                            data_low_reg <= '0';

                            timer     <= 0;
                            guard_cnt <= 0;
                            state     <= INHIBIT;

                        elsif timer < EDGE_TIMEOUT_CYCLES - 1 then

                            timer <= timer + 1;

                            if (clk_filt = '1') and (data_filt = '1') then
                                guard_cnt <= guard_cnt + 1;
                            else
                                guard_cnt <= 0;
                            end if;

                        else

                            tx_done_reg <= '1';
                            tx_ack_reg  <= '0';

                            clk_low_reg  <= '0';
                            data_low_reg <= '0';

                            timer     <= 0;
                            guard_cnt <= 0;
                            state     <= IDLE;

                        end if;

                    ------------------------------------------------
                    -- Keo CLK xuong it nhat 100 us (140 us)
                    ------------------------------------------------
                    when INHIBIT =>

                        if timer < INHIBIT_CYCLES - 1 then

                            timer <= timer + 1;

                        else

                            timer <= 0;

                            -- Request-to-send: keo DATA xuong 0 truoc khi nha CLK
                            data_low_reg <= '1';
                            clk_low_reg  <= '1';

                            state <= RTS_SETUP;

                        end if;

                    ------------------------------------------------
                    -- Giu DATA = 0 (Start bit) truoc khi nha CLK
                    -- de chuot nhan dung Request-to-Send
                    ------------------------------------------------
                    when RTS_SETUP =>

                        if timer < RTS_SETUP_CYCLES - 1 then

                            timer <= timer + 1;

                        else

                            timer <= 0;

                            -- Tha CLK de chuot tao 11 xung clock (D0..D7, P, Stop, ACK)
                            clk_low_reg  <= '0';
                            data_low_reg <= '1';

                            bit_index <= 0;
                            state <= WAIT_DATA_FALL;

                        end if;

                    ------------------------------------------------
                    -- Xung 1..8: cho CLK xuong de dat bit du lieu D0..D7
                    ------------------------------------------------
                    when WAIT_DATA_FALL =>

                        if (clk_prev = '1') and
                           (clk_filt = '0') then

                            -- Chi keo DATA xuong neu bit = 0
                            data_low_reg <= not tx_reg(bit_index);

                            timer <= 0;
                            state <= WAIT_DATA_RISE;

                        elsif timer < EDGE_TIMEOUT_CYCLES - 1 then

                            timer <= timer + 1;

                        else

                            tx_done_reg <= '1';
                            tx_ack_reg <= '0';

                            clk_low_reg <= '0';
                            data_low_reg <= '0';

                            state <= IDLE;

                        end if;

                    ------------------------------------------------
                    -- Chuot lay mau bit du lieu tai canh len xung 1..8
                    ------------------------------------------------
                    when WAIT_DATA_RISE =>

                        if (clk_prev = '0') and
                           (clk_filt = '1') then

                            timer <= 0;

                            if bit_index < 7 then

                                bit_index <= bit_index + 1;
                                state <= WAIT_DATA_FALL;

                            else

                                state <= WAIT_PARITY_FALL;

                            end if;

                        elsif timer < EDGE_TIMEOUT_CYCLES - 1 then

                            timer <= timer + 1;

                        else

                            tx_done_reg <= '1';
                            tx_ack_reg <= '0';

                            clk_low_reg <= '0';
                            data_low_reg <= '0';

                            state <= IDLE;

                        end if;

                    ------------------------------------------------
                    -- Xung 9: gui parity bit le
                    ------------------------------------------------
                    when WAIT_PARITY_FALL =>

                        if (clk_prev = '1') and
                           (clk_filt = '0') then

                            data_low_reg <= not parity_value;

                            timer <= 0;
                            state <= WAIT_PARITY_RISE;

                        elsif timer < EDGE_TIMEOUT_CYCLES - 1 then

                            timer <= timer + 1;

                        else

                            tx_done_reg <= '1';
                            tx_ack_reg <= '0';

                            clk_low_reg <= '0';
                            data_low_reg <= '0';

                            state <= IDLE;

                        end if;

                    when WAIT_PARITY_RISE =>

                        if (clk_prev = '0') and
                           (clk_filt = '1') then

                            timer <= 0;
                            state <= WAIT_STOP_FALL;

                        elsif timer < EDGE_TIMEOUT_CYCLES - 1 then

                            timer <= timer + 1;

                        else

                            tx_done_reg <= '1';
                            tx_ack_reg <= '0';

                            clk_low_reg <= '0';
                            data_low_reg <= '0';

                            state <= IDLE;

                        end if;

                    ------------------------------------------------
                    -- Xung 10: tha DATA de gui STOP bit = 1
                    ------------------------------------------------
                    when WAIT_STOP_FALL =>

                        if (clk_prev = '1') and
                           (clk_filt = '0') then

                            data_low_reg <= '0';

                            timer <= 0;
                            state <= WAIT_STOP_RISE;

                        elsif timer < EDGE_TIMEOUT_CYCLES - 1 then

                            timer <= timer + 1;

                        else

                            tx_done_reg <= '1';
                            tx_ack_reg <= '0';

                            clk_low_reg <= '0';
                            data_low_reg <= '0';

                            state <= IDLE;

                        end if;

                    when WAIT_STOP_RISE =>

                        if (clk_prev = '0') and
                           (clk_filt = '1') then

                            timer <= 0;
                            state <= WAIT_ACK_FALL;

                        elsif timer < EDGE_TIMEOUT_CYCLES - 1 then

                            timer <= timer + 1;

                        else

                            tx_done_reg <= '1';
                            tx_ack_reg <= '0';

                            clk_low_reg <= '0';
                            data_low_reg <= '0';

                            state <= IDLE;

                        end if;

                    ------------------------------------------------
                    -- Xung clock ACK thu 11: lay mau ACK ngay o canh
                    -- xuong (chuot keo DATA xuong truoc khi keo CLK xuong)
                    ------------------------------------------------
                    when WAIT_ACK_FALL =>

                        if (clk_prev = '1') and
                           (clk_filt = '0') then

                            if data_filt = '0' then
                                ack_seen <= '1';
                            else
                                ack_seen <= '0';
                            end if;

                            timer <= 0;
                            state <= WAIT_ACK_RISE;

                        elsif timer < EDGE_TIMEOUT_CYCLES - 1 then

                            timer <= timer + 1;

                        else

                            tx_done_reg <= '1';
                            tx_ack_reg <= '0';

                            clk_low_reg <= '0';
                            data_low_reg <= '0';

                            state <= IDLE;

                        end if;

                    ------------------------------------------------
                    -- Cho canh len cua xung ACK thu 11 roi bao ket qua
                    ------------------------------------------------
                    when WAIT_ACK_RISE =>

                        if (clk_prev = '0') and
                           (clk_filt = '1') then

                            tx_ack_reg  <= ack_seen;
                            tx_done_reg <= '1';

                            clk_low_reg  <= '0';
                            data_low_reg <= '0';

                            timer <= 0;
                            state <= IDLE;

                        elsif timer < EDGE_TIMEOUT_CYCLES - 1 then

                            timer <= timer + 1;

                        else

                            tx_done_reg <= '1';
                            tx_ack_reg <= '0';

                            clk_low_reg <= '0';
                            data_low_reg <= '0';

                            state <= IDLE;

                        end if;

                    when others =>

                        state <= IDLE;

                        clk_low_reg <= '0';
                        data_low_reg <= '0';

                end case;

            end if;

        end if;
    end process;

end Behavioral;