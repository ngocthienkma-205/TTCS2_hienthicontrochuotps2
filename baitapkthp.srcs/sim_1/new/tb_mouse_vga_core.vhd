library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_mouse_vga_core is
end tb_mouse_vga_core;

architecture sim of tb_mouse_vga_core is

    constant CLK_PERIOD : time := 40 ns;    -- 25 MHz
    constant T_Q        : time := 20 us;    -- 1/4 chu ky clock PS/2 (12,5 kHz)

    signal clk      : std_logic := '0';
    signal rst_n    : std_logic := '0';
    signal sim_done : boolean   := false;

    -- Dau ra VGA
    signal vga_hs : std_logic;
    signal vga_vs : std_logic;
    signal vga_r  : std_logic_vector(3 downto 0);
    signal vga_g  : std_logic_vector(3 downto 0);
    signal vga_b  : std_logic_vector(3 downto 0);

    -- Bus PS/2 open-drain dung chung voi DUT
    signal ps2_ck_pin  : std_logic;
    signal ps2_dat_pin : std_logic;

    -- 4 LED trang thai debug
    signal led : std_logic_vector(3 downto 0);

    -- Cac nguon lai open-drain tu ben ngoai (chuot, keo thap khoi dong, xung nhieu)
    signal mclk            : std_logic := 'Z';
    signal mdata           : std_logic := 'Z';
    signal ext_clk_hold    : std_logic := 'Z';
    signal glitch_clk      : std_logic := 'Z';
    signal glitch_data     : std_logic := 'Z';
    signal mouse_connected : boolean   := false;

    -- Bo dem giam sat VGA
    signal hs_fall_count : integer := 0;
    signal vs_fall_count : integer := 0;
    signal saw_bg_blue   : boolean := false;
    signal saw_fg_white  : boolean := false;

    function b2i(s : std_logic) return integer is
    begin
        if s = '1' then
            return 1;
        else
            return 0;
        end if;
    end function;

    -- Chuot gui 1 byte toi FPGA (start, 8 bit LSB truoc, parity le, stop)
    procedure mouse_send(
        constant b          : in  std_logic_vector(7 downto 0);
        constant bad_parity : in  boolean;
        signal   c          : out std_logic;
        signal   d          : out std_logic
    ) is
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
            if frame(i) = '0' then
                d <= '0';
            else
                d <= 'Z';
            end if;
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
    -- Clock 25 MHz & Reset active-low
    ------------------------------------------------------------
    clk_gen : process
    begin
        while not sim_done loop
            clk <= '0';
            wait for CLK_PERIOD / 2;
            clk <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    rst_n <= '0', '1' after 1 us;

    ------------------------------------------------------------
    -- Mo hinh bus open-drain + dien tro keo len yeu ('H')
    ------------------------------------------------------------
    ps2_ck_pin  <= 'H';
    ps2_ck_pin  <= mclk;
    ps2_ck_pin  <= ext_clk_hold;
    ps2_ck_pin  <= glitch_clk;

    ps2_dat_pin <= 'H';
    ps2_dat_pin <= mdata;
    ps2_dat_pin <= glitch_data;

    ------------------------------------------------------------
    -- DUT: mouse_vga_core
    ------------------------------------------------------------
    dut : entity work.mouse_vga_core
        generic map (
            INIT_POWER_ON_DELAY_CYCLES   => 250000,   -- 10 ms o 25 MHz
            INIT_RESPONSE_TIMEOUT_CYCLES => 5000000,  -- 200 ms o 25 MHz
            INIT_RETRY_LIMIT             => 10
        )
        port map (
            clk         => clk,
            rst_n       => rst_n,
            vga_hs      => vga_hs,
            vga_vs      => vga_vs,
            vga_r       => vga_r,
            vga_g       => vga_g,
            vga_b       => vga_b,
            ps2_ck_pin  => ps2_ck_pin,
            ps2_dat_pin => ps2_dat_pin,
            led         => led
        );

    ------------------------------------------------------------
    -- Giam sat tin hieu dong bo VGA va mau RGB hien thi
    ------------------------------------------------------------
    vga_monitor : process(clk)
        variable prev_hs : std_logic := '1';
        variable prev_vs : std_logic := '1';
    begin
        if rising_edge(clk) then
            if rst_n = '0' then
                prev_hs       := '1';
                prev_vs       := '1';
                hs_fall_count <= 0;
                vs_fall_count <= 0;
                saw_bg_blue   <= false;
                saw_fg_white  <= false;
            else
                if (prev_hs = '1') and (vga_hs = '0') then
                    hs_fall_count <= hs_fall_count + 1;
                end if;

                if (prev_vs = '1') and (vga_vs = '0') then
                    vs_fall_count <= vs_fall_count + 1;
                end if;

                if (vga_r = "0000") and (vga_g = "0000") and (vga_b = "1111") then
                    saw_bg_blue <= true;
                end if;

                if (vga_r = "1111") and (vga_g = "1111") and (vga_b = "1111") then
                    saw_fg_white <= true;
                end if;

                prev_hs := vga_hs;
                prev_vs := vga_vs;
            end if;
        end if;
    end process;

    ------------------------------------------------------------
    -- Model chuot PS/2 (hoat dong sau khi cam chuot vao bus)
    ------------------------------------------------------------
    mouse_model : process
        variable cmd, arg   : std_logic_vector(7 downto 0);
        variable r1, r2, r3 : integer := 0;

        -- Chuot nhan 1 byte tu host theo dung chuan PS/2 11 xung clock:
        -- Start (DATA = 0) duoc keo o buoc Request-to-Send truoc khi nha CLK;
        -- Xung 1..8 = D0..D7, Xung 9 = Parity le, Xung 10 = Stop (1), Xung 11 = ACK (0)
        procedure mouse_receive(variable result : out std_logic_vector(7 downto 0)) is
            variable bits        : std_logic_vector(0 to 9);
            variable p           : std_logic;
            variable t_low_start : time;
        begin
            -- Cho host keo CLK xuong inhibit (>= 100 us) roi nha CLK va giu DATA = 0 (Start / RTS)
            loop
                if to_X01(ps2_ck_pin) /= '0' then
                    wait until to_X01(ps2_ck_pin) = '0';
                end if;
                t_low_start := now;
                wait until to_X01(ps2_ck_pin) = '1';
                exit when ((now - t_low_start) >= 100 us) and (to_X01(ps2_dat_pin) = '0');
            end loop;

            for i in 0 to 9 loop
                wait for T_Q;
                mclk <= '0';
                wait for 2 * T_Q;
                bits(i) := to_X01(ps2_dat_pin);
                mclk <= 'Z';
                wait for T_Q;
            end loop;

            p := '0';
            for i in 0 to 8 loop
                p := p xor bits(i);
            end loop;
            assert bits(9) = '1' report "Stop bit host gui sai" severity error;
            assert p = '1'       report "Parity host gui sai"   severity error;

            for i in 0 to 7 loop
                result(i) := bits(i);
            end loop;

            -- Xung ACK thu 11 (nha DATA va CLK cung luc o canh len)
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

        wait until mouse_connected;

        -- Chuot gui BAT (AA 00) khi vua duoc cap nguon (trong luc POWER_WAIT luot 2)
        wait for 2 ms;
        mouse_send(x"AA", false, mclk, mdata);
        wait for 500 us;
        mouse_send(x"00", false, mclk, mdata);

        loop
            mouse_receive(cmd);
            wait for 150 us;

            case cmd is
                when x"FF" =>
                    r1 := 0;
                    r2 := 0;
                    r3 := 0;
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
                        mouse_send(x"03", false, mclk, mdata);  -- IntelliMouse wheel
                    else
                        mouse_send(x"00", false, mclk, mdata);
                    end if;

                when x"F4" =>
                    mouse_send(x"FA", false, mclk, mdata);
                    mclk  <= 'Z';
                    mdata <= 'Z';
                    exit;

                when others =>
                    mouse_send(x"FA", false, mclk, mdata);
            end case;
        end loop;

        -- Nhuong hoan toan bus PS/2 cho stimulus gui cac goi du lieu chuot
        mclk  <= 'Z';
        mdata <= 'Z';
        wait;
    end process;

    ------------------------------------------------------------
    -- Kich ban kiem tra toan dien mouse_vga_core
    ------------------------------------------------------------
    stimulus : process
        variable errors    : integer := 0;
        variable led3_prev : std_logic;

        procedure expect_bit(
            constant name     : in string;
            constant actual   : in std_logic;
            constant expected : in std_logic
        ) is
        begin
            if actual /= expected then
                report "FAIL " & name & ": mong doi " & integer'image(b2i(expected))
                       & ", thuc te " & integer'image(b2i(actual)) severity error;
                errors := errors + 1;
            else
                report "ok   " & name & " = " & integer'image(b2i(actual)) severity note;
            end if;
        end procedure;

        procedure send_packet_with_glitch(
            constant h, x, y, z : in std_logic_vector(7 downto 0)
        ) is
        begin
            -- Chen glitch ~120 ns tren CLK truoc goi
            glitch_clk <= '0';
            wait for 120 ns;
            glitch_clk <= 'Z';
            wait for 1 us;

            mouse_send(h, false, mclk, mdata);
            -- Chen glitch ~120 ns tren CLK va DATA giua cac byte
            glitch_clk  <= '0';
            glitch_data <= '0';
            wait for 120 ns;
            glitch_clk  <= 'Z';
            glitch_data <= 'Z';
            wait for 300 us;

            mouse_send(x, false, mclk, mdata);
            wait for 300 us;
            mouse_send(y, false, mclk, mdata);
            wait for 300 us;
            mouse_send(z, false, mclk, mdata);
            wait for 1 ms;
        end procedure;

    begin
        -- Kich ban A: Keo thap CLK luc bat nguon (chua cam chuot)
        ext_clk_hold <= '0';
        wait until rst_n = '1';

        -- Cho qua 10 ms POWER_ON_DELAY + 15 ms WAIT_IDLE timeout (25 ms)
        wait for 28 ms;

        -- Kiem tra transmitter khong treo va initializer chua bao loi
        expect_bit("led(0) ready khi bus keo thap", led(0), '0');
        expect_bit("led(2) init_error khi dang retry", led(2), '0');

        -- Nha bus va cam chuot vao he thong tai ~28 ms
        ext_clk_hold <= 'Z';
        wait for 2 us;
        expect_bit("ps2_ck_pin nha ve 1 sau khi tha bus", to_X01(ps2_ck_pin), '1');

        mouse_connected <= true;

        -- Cho chuoi retry thu 2 khoi tao xong (~10 ms POWER_WAIT + giao tiep)
        wait until led(0) = '1' for 80 ms;
        wait for 2 ms;

        -- Kich ban C1: Kiem tra 4 LED sau khoi tao
        expect_bit("led(0) ready",           led(0), '1');
        expect_bit("led(1) wheel_supported", led(1), '1');
        expect_bit("led(2) init_error",      led(2), '0');
        expect_bit("led(3) pkt_toggle ban dau", led(3), '0');

        -- Kich ban B + C2: Gui goi di chuyen kem xung glitch ~120 ns
        led3_prev := led(3);
        send_packet_with_glitch(x"08", x"0A", x"05", x"00");
        expect_bit("led(3) dao sau goi di chuyen co glitch 120 ns", led(3), not led3_prev);

        -- Kich ban C3: Gui goi wheel cuon kem xung glitch ~120 ns
        led3_prev := led(3);
        send_packet_with_glitch(x"08", x"00", x"00", x"01");
        expect_bit("led(3) dao sau goi wheel co glitch 120 ns", led(3), not led3_prev);

        -- Kich ban D: Kiem tra VGA hsync, vsync va RGB quet qua chu/con tro
        if hs_fall_count <= 500 then
            report "FAIL VGA HSYNC: so xung thap qua it = " & integer'image(hs_fall_count)
                severity error;
            errors := errors + 1;
        else
            report "ok   VGA HSYNC pulses = " & integer'image(hs_fall_count) severity note;
        end if;

        if vs_fall_count < 2 then
            report "FAIL VGA VSYNC: so khung hinh qua it = " & integer'image(vs_fall_count)
                severity error;
            errors := errors + 1;
        else
            report "ok   VGA VSYNC frames = " & integer'image(vs_fall_count) severity note;
        end if;

        if not saw_bg_blue then
            report "FAIL VGA RGB: khong thay mau nen xanh (000F)" severity error;
            errors := errors + 1;
        else
            report "ok   VGA RGB thay mau nen xanh (000F)" severity note;
        end if;

        if not saw_fg_white then
            report "FAIL VGA RGB: khong thay mau chu/con tro trang (FFF)" severity error;
            errors := errors + 1;
        else
            report "ok   VGA RGB thay mau chu/con tro trang (FFF)" severity note;
        end if;

        if errors = 0 then
            report "=== TAT CA TEST TB_MOUSE_VGA_CORE PASS ===" severity note;
        else
            report "=== CO " & integer'image(errors) & " TEST FAIL TRONG TB_MOUSE_VGA_CORE ==="
                severity error;
        end if;

        sim_done <= true;
        wait;
    end process;

end sim;
