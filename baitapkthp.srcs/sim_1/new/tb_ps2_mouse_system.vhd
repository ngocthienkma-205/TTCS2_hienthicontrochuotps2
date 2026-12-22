library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_ps2_mouse_system is
end tb_ps2_mouse_system;

architecture sim of tb_ps2_mouse_system is

    constant CLK_PERIOD : time := 40 ns;    -- 25 MHz
    constant T_Q        : time := 20 us;    -- 1/4 chu ky clock PS/2 (12,5 kHz)

    signal clk      : std_logic := '0';
    signal rst_n    : std_logic := '0';
    signal sim_done : boolean   := false;

    -- Bus PS/2 open-drain
    signal ps2_clk_bus  : std_logic;
    signal ps2_data_bus : std_logic;
    signal clk_rd       : std_logic;
    signal data_rd      : std_logic;

    -- Phia chuot (nha = 'Z')
    signal mclk  : std_logic := 'Z';
    signal mdata : std_logic := 'Z';

    -- Phia FPGA
    signal ps2_clk_low  : std_logic;
    signal ps2_data_low : std_logic;
    signal t_inhibit    : time := 0 ns;

    signal tx_start : std_logic;
    signal tx_data  : std_logic_vector(7 downto 0);
    signal tx_busy  : std_logic;
    signal tx_done  : std_logic;
    signal tx_ack   : std_logic;

    signal rx_rst   : std_logic;
    signal rx_data  : std_logic_vector(7 downto 0);
    signal rx_valid : std_logic;
    signal rx_count : integer := 0;

    signal ready           : std_logic;
    signal wheel_supported : std_logic;
    signal init_error      : std_logic;

    signal dec_dx, dec_dy       : std_logic_vector(7 downto 0);
    signal dec_wheel            : std_logic_vector(3 downto 0);
    signal dec_wheel_valid      : std_logic;
    signal dec_move_valid       : std_logic;

    signal cursor_x, cursor_y, scroll_offset : std_logic_vector(9 downto 0);

    function b2i(s : std_logic) return integer is
    begin
        if s = '1' then return 1; else return 0; end if;
    end function;

    -- Chuot gui 1 byte toi host (start, 8 bit LSB truoc, parity le, stop)
    procedure mouse_send(
        constant b          : in  std_logic_vector(7 downto 0);
        constant bad_parity : in  boolean;
        signal   c          : out std_logic;
        signal   d          : out std_logic) is
        variable frame : std_logic_vector(0 to 10);
        variable p     : std_logic := '0';
    begin
        for i in 0 to 7 loop
            p := p xor b(i);
        end loop;

        frame(0) := '0';
        for i in 0 to 7 loop
            frame(i + 1) := b(i);
        end loop;
        frame(9) := not p;
        if bad_parity then
            frame(9) := p;
        end if;
        frame(10) := '1';

        for i in 0 to 10 loop
            if frame(i) = '0' then d <= '0'; else d <= 'Z'; end if;
            wait for T_Q;
            c <= '0';
            wait for 2 * T_Q;
            c <= 'Z';
            wait for T_Q;
        end loop;
        d <= 'Z';
    end procedure;

begin

    ------------------------------------------------------------
    -- Clock, reset
    ------------------------------------------------------------
    clk_gen : process
    begin
        while not sim_done loop
            clk <= '0'; wait for CLK_PERIOD / 2;
            clk <= '1'; wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    rst_n <= '0', '1' after 1 us;

    ------------------------------------------------------------
    -- Bus PS/2: pull-up + FPGA keo thap + chuot keo thap
    ------------------------------------------------------------
    ps2_clk_bus  <= 'H';
    ps2_clk_bus  <= '0' when ps2_clk_low  = '1' else 'Z';
    ps2_clk_bus  <= mclk;

    ps2_data_bus <= 'H';
    ps2_data_bus <= '0' when ps2_data_low = '1' else 'Z';
    ps2_data_bus <= mdata;

    clk_rd  <= to_x01(ps2_clk_bus);
    data_rd <= to_x01(ps2_data_bus);

    -- Giong Block Design: reset receiver = rst AND NOT busy
    rx_rst <= rst_n and (not tx_busy);

    ------------------------------------------------------------
    -- DUT
    ------------------------------------------------------------
    u_rx : entity work.ps2_receiver
        port map (
            clk        => clk,
            rst        => rx_rst,
            ps2_clk_in => clk_rd,
            ps2_data   => data_rd,
            data_out   => rx_data,
            data_valid => rx_valid
        );

    u_tx : entity work.ps2_transmitter
        port map (
            clk          => clk,
            rst          => rst_n,
            tx_start     => tx_start,
            tx_data      => tx_data,
            ps2_clk_in   => clk_rd,
            ps2_data     => data_rd,
            ps2_clk_low  => ps2_clk_low,
            ps2_data_low => ps2_data_low,
            busy         => tx_busy,
            tx_done      => tx_done,
            tx_ack       => tx_ack
        );

    u_init : entity work.mouse_initializer
        generic map (
            RESPONSE_TIMEOUT_CYCLES => 5000000,    -- 200 ms
            POWER_ON_DELAY_CYCLES   => 1250000,    -- 50 ms
            RETRY_LIMIT             => 0
        )
        port map (
            clk             => clk,
            rst             => rst_n,
            rx_data         => rx_data,
            rx_valid        => rx_valid,
            tx_data         => tx_data,
            tx_start        => tx_start,
            tx_busy         => tx_busy,
            tx_done         => tx_done,
            tx_ack          => tx_ack,
            ready           => ready,
            wheel_supported => wheel_supported,
            init_error      => init_error
        );

    u_dec : entity work.mouse_decoder
        port map (
            clk            => clk,
            rst            => rst_n,
            data_in        => rx_data,
            data_valid     => rx_valid,
            wheel_enable   => wheel_supported,
            left_button    => open,
            right_button   => open,
            middle_button  => open,
            delta_x        => dec_dx,
            delta_y        => dec_dy,
            wheel_delta    => dec_wheel,
            wheel_valid    => dec_wheel_valid,
            x_overflow     => open,
            y_overflow     => open,
            packet_valid   => open,
            movement_valid => dec_move_valid
        );

    u_cur : entity work.cursor_controller
        port map (
            clk            => clk,
            rst            => rst_n,
            delta_x        => dec_dx,
            delta_y        => dec_dy,
            movement_valid => dec_move_valid,
            wheel_delta    => dec_wheel,
            wheel_valid    => dec_wheel_valid,
            cursor_x       => cursor_x,
            cursor_y       => cursor_y,
            scroll_offset  => scroll_offset
        );

    ------------------------------------------------------------
    -- Dem so byte receiver nhan (phat hien echo lenh cua host)
    ------------------------------------------------------------
    count_proc : process(clk)
    begin
        if rising_edge(clk) then
            if rx_valid = '1' then
                rx_count <= rx_count + 1;
            end if;
        end if;
    end process;

    -- Ghi lai thoi diem host bat dau inhibit
    inhibit_mon : process(ps2_clk_low)
    begin
        if rising_edge(ps2_clk_low) then
            t_inhibit <= now;
        end if;
    end process;

    ------------------------------------------------------------
    -- Model chuot PS/2 phan ung voi lenh cua host
    ------------------------------------------------------------
    mouse_model : process
        variable cmd, arg   : std_logic_vector(7 downto 0);
        variable r1, r2, r3 : integer := 0;

        -- Chuot nhan 1 byte tu host theo dung chuan PS/2 11 xung clock:
        -- Start (DATA = 0) duoc keo o buoc Request-to-Send truoc khi nha CLK;
        -- Xung 1..8 = D0..D7, Xung 9 = Parity le, Xung 10 = Stop (1), Xung 11 = ACK (0)
        procedure mouse_receive(variable result : out std_logic_vector(7 downto 0)) is
            variable bits : std_logic_vector(0 to 9);
            variable p    : std_logic;
        begin
            if ps2_clk_low /= '1' then
                wait until ps2_clk_low = '1';
            end if;
            wait until ps2_clk_low = '0';

            assert (now - t_inhibit) >= 100 us
                report "Host inhibit CLK ngan hon 100 us" severity error;
            assert ps2_data_low = '1'
                report "Host khong keo DATA xuong (Start / request-to-send) khi nha CLK"
                severity error;

            for i in 0 to 9 loop
                wait for T_Q;
                mclk <= '0';
                wait for 2 * T_Q;
                bits(i) := data_rd;        -- lay mau truoc khi nha clock (canh len)
                mclk <= 'Z';
                wait for T_Q;
            end loop;

            p := '0';
            for i in 0 to 8 loop
                p := p xor bits(i);
            end loop;
            assert bits(9) = '1' report "Stop bit sai" severity error;
            assert p = '1'       report "Parity host gui khong phai parity le" severity error;

            for i in 0 to 7 loop
                result(i) := bits(i);
            end loop;

            -- ACK: keo DATA xuong, xung clock thu 11, roi nha DATA va CLK CUNG LUC
            mdata <= '0';
            wait for T_Q;
            mclk <= '0';
            wait for 2 * T_Q;
            mdata <= 'Z';
            mclk  <= 'Z';
            wait for T_Q;
        end procedure;

    begin
        mclk  <= 'Z';
        mdata <= 'Z';

        -- Chuot tu gui AA 00 luc cap nguon (xay ra khi initializer con dang cho)
        wait for 20 ms;
        mouse_send(x"AA", false, mclk, mdata);
        wait for 500 us;
        mouse_send(x"00", false, mclk, mdata);

        loop
            mouse_receive(cmd);
            wait for 150 us;

            case cmd is

                when x"FF" =>
                    r1 := 0; r2 := 0; r3 := 0;
                    mouse_send(x"FA", false, mclk, mdata);
                    wait for 3 ms;
                    mouse_send(x"AA", false, mclk, mdata);
                    wait for 500 us;
                    mouse_send(x"00", false, mclk, mdata);

                when x"F3" =>
                    mouse_send(x"FA", false, mclk, mdata);
                    mouse_receive(arg);
                    wait for 150 us;
                    mouse_send(x"FA", false, mclk, mdata);
                    r1 := r2;
                    r2 := r3;
                    r3 := to_integer(unsigned(arg));

                when x"F2" =>
                    mouse_send(x"FA", false, mclk, mdata);
                    wait for 150 us;
                    if r1 = 200 and r2 = 100 and r3 = 80 then
                        mouse_send(x"03", false, mclk, mdata);   -- chuot co wheel
                    else
                        mouse_send(x"00", false, mclk, mdata);
                    end if;

                when others =>
                    mouse_send(x"FA", false, mclk, mdata);

            end case;
        end loop;
    end process;

    ------------------------------------------------------------
    -- Kich ban kiem tra
    ------------------------------------------------------------
    stimulus : process
        variable errors : integer := 0;

        procedure expect(
            constant name     : in string;
            constant actual   : in integer;
            constant expected : in integer) is
        begin
            if actual /= expected then
                report "FAIL " & name & ": mong doi " & integer'image(expected)
                       & ", thuc te " & integer'image(actual) severity error;
                errors := errors + 1;
            else
                report "ok   " & name & " = " & integer'image(actual) severity note;
            end if;
        end procedure;

        -- Goi 4 byte (chuot co wheel), cach nhau 300 us
        procedure send_packet(
            constant h, x, y, z : in std_logic_vector(7 downto 0)) is
        begin
            mouse_send(h, false, mclk, mdata); wait for 300 us;
            mouse_send(x, false, mclk, mdata); wait for 300 us;
            mouse_send(y, false, mclk, mdata); wait for 300 us;
            mouse_send(z, false, mclk, mdata); wait for 1 ms;
        end procedure;

    begin
        wait until rst_n = '1';

        --------------------------------------------------------
        -- 1. Khoi tao
        --------------------------------------------------------
        wait until ready = '1' for 300 ms;
        wait for 7 ms;     -- cho decoder tu dong bo lai sau cac byte khoi tao

        expect("ready",            b2i(ready), 1);
        expect("init_error",       b2i(init_error), 0);
        expect("wheel_supported",  b2i(wheel_supported), 1);
        -- Chuot gui dung 14 byte: 2 (AA 00 luc cap nguon) + 3 (FA AA 00 sau FF)
        -- + 6 (FA cho F3/C8/F3/64/F3/50) + 2 (FA 03 sau F2) + 1 (FA sau F4)
        -- Neu receiver bat nham echo lenh cua host thi so nay se lon hon 14
        expect("so byte receiver nhan luc khoi tao", rx_count, 14);
        expect("cursor_x sau khoi tao", to_integer(unsigned(cursor_x)), 320);
        expect("cursor_y sau khoi tao", to_integer(unsigned(cursor_y)), 240);
        expect("scroll sau khoi tao",   to_integer(unsigned(scroll_offset)), 260);

        --------------------------------------------------------
        -- 2. Di chuyen binh thuong: dx=+10, dy=+5 (len)
        --------------------------------------------------------
        send_packet(x"08", x"0A", x"05", x"00");
        expect("P1 cursor_x", to_integer(unsigned(cursor_x)), 330);
        expect("P1 cursor_y", to_integer(unsigned(cursor_y)), 235);

        --------------------------------------------------------
        -- 3. Di chuyen nhanh: dx=+200 (C8, dau 0), dy=-200 (38, dau 1)
        --    Bao hoa: dx=+127, dy=-128 -> y tang 128
        --------------------------------------------------------
        send_packet(x"28", x"C8", x"38", x"00");
        expect("P2 cursor_x (+200 bao hoa +127)", to_integer(unsigned(cursor_x)), 457);
        expect("P2 cursor_y (-200 bao hoa -128)", to_integer(unsigned(cursor_y)), 363);

        --------------------------------------------------------
        -- 4. dx = -5 (FB, dau 1)
        --------------------------------------------------------
        send_packet(x"18", x"FB", x"00", x"00");
        expect("P3 cursor_x", to_integer(unsigned(cursor_x)), 452);
        expect("P3 cursor_y", to_integer(unsigned(cursor_y)), 363);

        --------------------------------------------------------
        -- 5. Wheel +1 va -2 (buoc 12)
        --------------------------------------------------------
        send_packet(x"08", x"00", x"00", x"01");
        expect("P4 scroll (+1)", to_integer(unsigned(scroll_offset)), 272);
        send_packet(x"08", x"00", x"00", x"FE");
        expect("P5 scroll (-2)", to_integer(unsigned(scroll_offset)), 248);

        --------------------------------------------------------
        -- 6. Goi bi overflow: khong duoc di chuyen
        --------------------------------------------------------
        send_packet(x"48", x"7F", x"7F", x"00");
        expect("P6 cursor_x (overflow)", to_integer(unsigned(cursor_x)), 452);
        expect("P6 cursor_y (overflow)", to_integer(unsigned(cursor_y)), 363);

        --------------------------------------------------------
        -- 7. Mot khung sai parity phai bi bo, goi sau van dung
        --------------------------------------------------------
        mouse_send(x"55", true, mclk, mdata);
        wait for 1 ms;
        send_packet(x"08", x"02", x"00", x"00");
        expect("P7 cursor_x (sau khung sai parity)", to_integer(unsigned(cursor_x)), 454);

        --------------------------------------------------------
        -- 8. Goi bi mat byte: chi gui 2/4 byte, cho 6 ms, roi gui goi day du
        --------------------------------------------------------
        mouse_send(x"08", false, mclk, mdata); wait for 300 us;
        mouse_send(x"0A", false, mclk, mdata);
        wait for 6 ms;
        send_packet(x"08", x"01", x"00", x"00");
        expect("P8 cursor_x (sau resync)", to_integer(unsigned(cursor_x)), 455);

        --------------------------------------------------------
        if errors = 0 then
            report "=== TAT CA TEST PASS ===" severity note;
        else
            report "=== CO " & integer'image(errors) & " TEST FAIL ===" severity error;
        end if;

        sim_done <= true;
        wait;
    end process;

end sim;