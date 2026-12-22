library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity mouse_vga_core is
    generic (
        INIT_POWER_ON_DELAY_CYCLES   : integer := 12500000; -- 0.5 s o 25 MHz
        INIT_RESPONSE_TIMEOUT_CYCLES : integer := 50000000; -- 2.0 s o 25 MHz
        INIT_RETRY_LIMIT             : integer := 1000000
    );
    Port (
        clk         : in    STD_LOGIC;                      -- 25 MHz
        rst_n       : in    STD_LOGIC;                      -- active-low

        vga_hs      : out   STD_LOGIC;
        vga_vs      : out   STD_LOGIC;
        vga_r       : out   STD_LOGIC_VECTOR(3 downto 0);
        vga_g       : out   STD_LOGIC_VECTOR(3 downto 0);
        vga_b       : out   STD_LOGIC_VECTOR(3 downto 0);

        -- Cac chan PS/2 (khong dat ten co chu "clk" de Vivado khong
        -- nhan nham la chan clock trong Block Design)
        ps2_ck_pin  : inout STD_LOGIC;
        ps2_dat_pin : inout STD_LOGIC;

        -- 4 LED trang thai debug (LD4..LD7 tren Arty A7-35T)
        led         : out   STD_LOGIC_VECTOR(3 downto 0)
    );
end mouse_vga_core;

architecture Behavioral of mouse_vga_core is

    signal clk_rd, data_rd           : STD_LOGIC;
    signal ps2_clk_low, ps2_data_low : STD_LOGIC;

    signal tx_start, tx_busy, tx_done, tx_ack : STD_LOGIC;
    signal tx_data : STD_LOGIC_VECTOR(7 downto 0);

    signal rx_rst, rx_valid, dec_rx_valid : STD_LOGIC;
    signal rx_data : STD_LOGIC_VECTOR(7 downto 0);

    signal ready, wheel_supported, init_error : STD_LOGIC;
    signal pkt_toggle : STD_LOGIC := '0';

    signal dec_dx, dec_dy  : STD_LOGIC_VECTOR(7 downto 0);
    signal dec_wheel       : STD_LOGIC_VECTOR(3 downto 0);
    signal dec_wheel_valid : STD_LOGIC;
    signal dec_move_valid  : STD_LOGIC;

    signal cursor_x, cursor_y, scroll_offset : STD_LOGIC_VECTOR(9 downto 0);

    signal pixel_x, pixel_y : STD_LOGIC_VECTOR(9 downto 0);
    signal hsync, vsync, video_active : STD_LOGIC;
    signal red, green, blue : STD_LOGIC_VECTOR(3 downto 0);

begin

    -- Bus PS/2 open-drain: chi keo xuong 0 hoac tha noi
    ps2_ck_pin  <= '0' when ps2_clk_low  = '1' else 'Z';
    ps2_dat_pin <= '0' when ps2_data_low = '1' else 'Z';

    clk_rd  <= to_X01(ps2_ck_pin);
    data_rd <= to_X01(ps2_dat_pin);

    -- Receiver bi giu reset khi transmitter dang gui lenh
    rx_rst <= rst_n and (not tx_busy);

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
            RESPONSE_TIMEOUT_CYCLES => INIT_RESPONSE_TIMEOUT_CYCLES,
            POWER_ON_DELAY_CYCLES   => INIT_POWER_ON_DELAY_CYCLES,
            RETRY_LIMIT             => INIT_RETRY_LIMIT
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

    -- Chi dua du lieu cho decoder sau khi qua trinh khoi tao hoan tat
    dec_rx_valid <= rx_valid and ready;

    u_dec : entity work.mouse_decoder
        port map (
            clk            => clk,
            rst            => rst_n,
            data_in        => rx_data,
            data_valid     => dec_rx_valid,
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

    u_vga : entity work.vga_controller
        port map (
            clk_pixel    => clk,
            rst          => rst_n,
            pixel_x      => pixel_x,
            pixel_y      => pixel_y,
            hsync        => hsync,
            vsync        => vsync,
            video_active => video_active
        );

    u_rend : entity work.cursor_renderer
        port map (
            pixel_x       => pixel_x,
            pixel_y       => pixel_y,
            video_active  => video_active,
            cursor_x      => cursor_x,
            cursor_y      => cursor_y,
            scroll_offset => scroll_offset,
            red           => red,
            green         => green,
            blue          => blue
        );

    -- Dao trang thai LED(3) moi khi co goi di chuyen / cuon hop le
    process(clk)
    begin
        if rising_edge(clk) then
            if rst_n = '0' then
                pkt_toggle <= '0';
            else
                if (dec_move_valid = '1') or (dec_wheel_valid = '1') then
                    pkt_toggle <= not pkt_toggle;
                end if;
            end if;
        end if;
    end process;

    led(0) <= ready;
    led(1) <= wheel_supported;
    led(2) <= init_error;
    led(3) <= pkt_toggle;

    -- Dang ky dau ra VGA cung luc (bo glitch, de dat timing)
    process(clk)
    begin
        if rising_edge(clk) then
            vga_hs <= hsync;
            vga_vs <= vsync;
            vga_r  <= red;
            vga_g  <= green;
            vga_b  <= blue;
        end if;
    end process;

end Behavioral;