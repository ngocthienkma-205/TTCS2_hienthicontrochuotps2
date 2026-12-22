library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity mouse_initializer is
    generic (
        RESPONSE_TIMEOUT_CYCLES : integer := 50000000;  -- 2 s o 25 MHz
        POWER_ON_DELAY_CYCLES   : integer := 12500000;  -- 0.5 s, cho chuot tu kiem tra xong
        RETRY_LIMIT             : integer := 3          -- so lan thu lai ca chuoi khoi tao
    );
    Port (
        clk             : in  STD_LOGIC;
        rst             : in  STD_LOGIC;

        rx_data         : in  STD_LOGIC_VECTOR(7 downto 0);
        rx_valid        : in  STD_LOGIC;

        tx_data         : out STD_LOGIC_VECTOR(7 downto 0);
        tx_start        : out STD_LOGIC;
        tx_busy         : in  STD_LOGIC;
        tx_done         : in  STD_LOGIC;
        tx_ack          : in  STD_LOGIC;

        ready           : out STD_LOGIC;
        wheel_supported : out STD_LOGIC;
        init_error      : out STD_LOGIC
    );
end mouse_initializer;

architecture Behavioral of mouse_initializer is

    type state_type is (
        POWER_WAIT,

        SEND_RESET,
        WAIT_RESET_TX,
        WAIT_BAT,
        WAIT_RESET_ID,

        SEND_RATE_COMMAND,
        WAIT_RATE_TX,
        WAIT_RATE_ACK,
        WAIT_WHEEL_ID,

        SEND_ENABLE,
        WAIT_ENABLE_TX,
        WAIT_ENABLE_ACK,

        READY_STATE,
        FAIL_STATE,
        ERROR_STATE
    );

    signal state : state_type := POWER_WAIT;

    -- F3 C8 F3 64 F3 50 F2
    type command_array is array (0 to 6)
        of STD_LOGIC_VECTOR(7 downto 0);

    constant WHEEL_COMMANDS : command_array := (
        x"F3", x"C8",
        x"F3", x"64",
        x"F3", x"50",
        x"F2"
    );

    signal command_index : integer range 0 to 6 := 0;

    signal tx_data_reg  : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');
    signal tx_start_reg : STD_LOGIC := '0';

    signal wheel_reg    : STD_LOGIC := '0';
    signal ready_reg    : STD_LOGIC := '0';
    signal error_reg    : STD_LOGIC := '0';

    signal timeout_cnt  : integer range 0 to RESPONSE_TIMEOUT_CYCLES := 0;
    signal delay_cnt    : integer range 0 to POWER_ON_DELAY_CYCLES := 0;
    signal retry_cnt    : integer range 0 to RETRY_LIMIT := 0;

begin

    tx_data         <= tx_data_reg;
    tx_start        <= tx_start_reg;

    ready           <= ready_reg;
    wheel_supported <= wheel_reg;
    init_error      <= error_reg;

    process(clk)
    begin
        if rising_edge(clk) then

            if rst = '0' then

                state <= POWER_WAIT;

                command_index <= 0;

                tx_data_reg  <= (others => '0');
                tx_start_reg <= '0';

                wheel_reg <= '0';
                ready_reg <= '0';
                error_reg <= '0';

                timeout_cnt <= 0;
                delay_cnt   <= 0;
                retry_cnt   <= 0;

            else

                tx_start_reg <= '0';

                case state is

                    ------------------------------------------------
                    -- Cho chuot on dinh sau khi cap nguon / truoc khi thu lai
                    ------------------------------------------------
                    when POWER_WAIT =>

                        if delay_cnt >= POWER_ON_DELAY_CYCLES then
                            timeout_cnt <= 0;
                            state <= SEND_RESET;
                        else
                            delay_cnt <= delay_cnt + 1;
                        end if;

                    ------------------------------------------------
                    -- RESET (FF)
                    ------------------------------------------------
                    when SEND_RESET =>

                        if tx_busy = '0' then
                            tx_data_reg  <= x"FF";
                            tx_start_reg <= '1';
                            timeout_cnt  <= 0;
                            state <= WAIT_RESET_TX;
                        end if;

                    when WAIT_RESET_TX =>

                        if tx_done = '1' then
                            if tx_ack = '1' then
                                timeout_cnt <= 0;
                                state <= WAIT_BAT;
                            else
                                state <= FAIL_STATE;
                            end if;
                        elsif timeout_cnt >= RESPONSE_TIMEOUT_CYCLES - 1 then
                            state <= FAIL_STATE;
                        else
                            timeout_cnt <= timeout_cnt + 1;
                        end if;

                    -- Chuot tra FA (bo qua), roi AA (BAT OK)
                    when WAIT_BAT =>

                        if rx_valid = '1' then
                            if rx_data = x"AA" then
                                timeout_cnt <= 0;
                                state <= WAIT_RESET_ID;
                            elsif (rx_data = x"FC") or (rx_data = x"FE") then
                                state <= FAIL_STATE;
                            end if;
                        elsif timeout_cnt >= RESPONSE_TIMEOUT_CYCLES - 1 then
                            state <= FAIL_STATE;
                        else
                            timeout_cnt <= timeout_cnt + 1;
                        end if;

                    when WAIT_RESET_ID =>

                        if rx_valid = '1' then
                            if rx_data = x"00" then
                                command_index <= 0;
                                timeout_cnt   <= 0;
                                state <= SEND_RATE_COMMAND;
                            else
                                state <= FAIL_STATE;
                            end if;
                        elsif timeout_cnt >= RESPONSE_TIMEOUT_CYCLES - 1 then
                            state <= FAIL_STATE;
                        else
                            timeout_cnt <= timeout_cnt + 1;
                        end if;

                    ------------------------------------------------
                    -- Chuoi nhan dien wheel
                    ------------------------------------------------
                    when SEND_RATE_COMMAND =>

                        if tx_busy = '0' then
                            tx_data_reg  <= WHEEL_COMMANDS(command_index);
                            tx_start_reg <= '1';
                            timeout_cnt  <= 0;
                            state <= WAIT_RATE_TX;
                        end if;

                    when WAIT_RATE_TX =>

                        if tx_done = '1' then
                            if tx_ack = '1' then
                                timeout_cnt <= 0;
                                state <= WAIT_RATE_ACK;
                            else
                                state <= FAIL_STATE;
                            end if;
                        elsif timeout_cnt >= RESPONSE_TIMEOUT_CYCLES - 1 then
                            state <= FAIL_STATE;
                        else
                            timeout_cnt <= timeout_cnt + 1;
                        end if;

                    when WAIT_RATE_ACK =>

                        if rx_valid = '1' then
                            if rx_data = x"FA" then
                                timeout_cnt <= 0;
                                if command_index = 6 then
                                    state <= WAIT_WHEEL_ID;
                                else
                                    command_index <= command_index + 1;
                                    state <= SEND_RATE_COMMAND;
                                end if;
                            else
                                state <= FAIL_STATE;
                            end if;
                        elsif timeout_cnt >= RESPONSE_TIMEOUT_CYCLES - 1 then
                            state <= FAIL_STATE;
                        else
                            timeout_cnt <= timeout_cnt + 1;
                        end if;

                    when WAIT_WHEEL_ID =>

                        if rx_valid = '1' then
                            if rx_data = x"03" then
                                wheel_reg <= '1';
                                state <= SEND_ENABLE;
                            elsif rx_data = x"00" then
                                wheel_reg <= '0';
                                state <= SEND_ENABLE;
                            else
                                state <= FAIL_STATE;
                            end if;
                            timeout_cnt <= 0;
                        elsif timeout_cnt >= RESPONSE_TIMEOUT_CYCLES - 1 then
                            state <= FAIL_STATE;
                        else
                            timeout_cnt <= timeout_cnt + 1;
                        end if;

                    ------------------------------------------------
                    -- ENABLE DATA REPORTING (F4)
                    ------------------------------------------------
                    when SEND_ENABLE =>

                        if tx_busy = '0' then
                            tx_data_reg  <= x"F4";
                            tx_start_reg <= '1';
                            timeout_cnt  <= 0;
                            state <= WAIT_ENABLE_TX;
                        end if;

                    when WAIT_ENABLE_TX =>

                        if tx_done = '1' then
                            if tx_ack = '1' then
                                timeout_cnt <= 0;
                                state <= WAIT_ENABLE_ACK;
                            else
                                state <= FAIL_STATE;
                            end if;
                        elsif timeout_cnt >= RESPONSE_TIMEOUT_CYCLES - 1 then
                            state <= FAIL_STATE;
                        else
                            timeout_cnt <= timeout_cnt + 1;
                        end if;

                    when WAIT_ENABLE_ACK =>

                        if rx_valid = '1' then
                            if rx_data = x"FA" then
                                ready_reg <= '1';
                                state <= READY_STATE;
                            else
                                state <= FAIL_STATE;
                            end if;
                        elsif timeout_cnt >= RESPONSE_TIMEOUT_CYCLES - 1 then
                            state <= FAIL_STATE;
                        else
                            timeout_cnt <= timeout_cnt + 1;
                        end if;

                    when READY_STATE =>

                        ready_reg <= '1';

                    ------------------------------------------------
                    -- Loi: thu lai tu dau neu con luot, het luot thi ERROR
                    ------------------------------------------------
                    when FAIL_STATE =>

                        if retry_cnt < RETRY_LIMIT then
                            retry_cnt     <= retry_cnt + 1;
                            delay_cnt     <= 0;
                            command_index <= 0;
                            wheel_reg     <= '0';
                            state <= POWER_WAIT;
                        else
                            state <= ERROR_STATE;
                        end if;

                    when ERROR_STATE =>

                        ready_reg <= '0';
                        error_reg <= '1';

                end case;

            end if;
        end if;
    end process;

end Behavioral;