
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_vga_controller is
end tb_vga_controller;

architecture Behavioral of tb_vga_controller is

    -- Clock 25 MHz (chu ky 40 ns)
    constant CLK_PERIOD : time := 40 ns;

    -- VGA 640x480
    constant H_DISPLAY : integer := 640;
    constant H_FRONT   : integer := 16;
    constant H_SYNC    : integer := 96;
    constant H_BACK    : integer := 48;

    constant V_DISPLAY : integer := 480;
    constant V_FRONT   : integer := 10;
    constant V_SYNC    : integer := 2;
    constant V_BACK    : integer := 33;

    constant H_TOTAL : integer :=
        H_DISPLAY + H_FRONT + H_SYNC + H_BACK;

    constant V_TOTAL : integer :=
        V_DISPLAY + V_FRONT + V_SYNC + V_BACK;

    constant TOTAL_PIXELS : integer := H_TOTAL * V_TOTAL;

    signal clk_pixel    : STD_LOGIC := '0';
    signal rst          : STD_LOGIC := '0';
    signal sim_done     : boolean   := false;

    signal pixel_x      : STD_LOGIC_VECTOR(9 downto 0);
    signal pixel_y      : STD_LOGIC_VECTOR(9 downto 0);

    signal hsync        : STD_LOGIC;
    signal vsync        : STD_LOGIC;
    signal video_active : STD_LOGIC;

begin

    ----------------------------------------------------
    -- CLOCK GENERATION
    ----------------------------------------------------

    clk_gen : process
    begin
        while not sim_done loop
            clk_pixel <= '0';
            wait for CLK_PERIOD / 2;
            clk_pixel <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;


    ----------------------------------------------------
    -- DUT
    ----------------------------------------------------

    uut: entity work.vga_controller
        port map (
            clk_pixel    => clk_pixel,
            rst          => rst,

            pixel_x      => pixel_x,
            pixel_y      => pixel_y,

            hsync        => hsync,
            vsync        => vsync,
            video_active => video_active
        );


    ----------------------------------------------------
    -- STIMULUS
    ----------------------------------------------------

    stim_proc: process

        variable expected_hsync : STD_LOGIC;
        variable expected_vsync : STD_LOGIC;
        variable expected_active : STD_LOGIC;

        variable actual_x : integer;
        variable actual_y : integer;

    begin

        report "================================";
        report "START TB_VGA_CONTROLLER";
        report "================================";


        ------------------------------------------------
        -- TEST 1: RESET (active-low dong bo)
        ------------------------------------------------

        rst <= '0';

        wait until rising_edge(clk_pixel);
        wait for 1 ns;

        assert unsigned(pixel_x) = 0
            report "FAIL TEST 1: PIXEL X RESET"
            severity failure;

        assert unsigned(pixel_y) = 0
            report "FAIL TEST 1: PIXEL Y RESET"
            severity failure;

        assert hsync = '1'
            report "FAIL TEST 1: HSYNC RESET"
            severity failure;

        assert vsync = '1'
            report "FAIL TEST 1: VSYNC RESET"
            severity failure;

        assert video_active = '1'
            report "FAIL TEST 1: VIDEO ACTIVE RESET"
            severity failure;

        report "PASS TEST 1: RESET";


        ------------------------------------------------
        -- TEST 2: CHECK COMPLETE VGA FRAME
        ------------------------------------------------

        rst <= '1';

        wait for 1 ns;

        for y in 0 to V_TOTAL - 1 loop

            for x in 0 to H_TOTAL - 1 loop

                -- Expected pixel coordinates
                actual_x := to_integer(unsigned(pixel_x));
                actual_y := to_integer(unsigned(pixel_y));

                assert actual_x = x
                    report "FAIL TEST 2: PIXEL X INCORRECT"
                    severity failure;

                assert actual_y = y
                    report "FAIL TEST 2: PIXEL Y INCORRECT"
                    severity failure;


                ----------------------------------------
                -- Expected HSYNC
                ----------------------------------------

                if x >= H_DISPLAY + H_FRONT and
                   x < H_DISPLAY + H_FRONT + H_SYNC then

                    expected_hsync := '0';

                else

                    expected_hsync := '1';

                end if;


                ----------------------------------------
                -- Expected VSYNC
                ----------------------------------------

                if y >= V_DISPLAY + V_FRONT and
                   y < V_DISPLAY + V_FRONT + V_SYNC then

                    expected_vsync := '0';

                else

                    expected_vsync := '1';

                end if;


                ----------------------------------------
                -- Expected VIDEO ACTIVE
                ----------------------------------------

                if x < H_DISPLAY and y < V_DISPLAY then

                    expected_active := '1';

                else

                    expected_active := '0';

                end if;


                ----------------------------------------
                -- Check HSYNC
                ----------------------------------------

                assert hsync = expected_hsync
                    report "FAIL TEST 2: HSYNC INCORRECT"
                    severity failure;


                ----------------------------------------
                -- Check VSYNC
                ----------------------------------------

                assert vsync = expected_vsync
                    report "FAIL TEST 2: VSYNC INCORRECT"
                    severity failure;


                ----------------------------------------
                -- Check VIDEO ACTIVE
                ----------------------------------------

                assert video_active = expected_active
                    report "FAIL TEST 2: VIDEO ACTIVE INCORRECT"
                    severity failure;


                -- Move to next pixel
                wait until rising_edge(clk_pixel);
                wait for 1 ns;

            end loop;

        end loop;

        report "PASS TEST 2: COMPLETE VGA FRAME";
        report "CHECKED 420000 PIXELS";


        ------------------------------------------------
        -- TEST 3: FRAME RESTART
        ------------------------------------------------

        -- After the last pixel, counters must wrap to 0,0

        assert unsigned(pixel_x) = 0
            report "FAIL TEST 3: HORIZONTAL COUNTER NOT RESET"
            severity failure;

        assert unsigned(pixel_y) = 0
            report "FAIL TEST 3: VERTICAL COUNTER NOT RESET"
            severity failure;

        assert hsync = '1'
            report "FAIL TEST 3: HSYNC FRAME RESTART"
            severity failure;

        assert vsync = '1'
            report "FAIL TEST 3: VSYNC FRAME RESTART"
            severity failure;

        assert video_active = '1'
            report "FAIL TEST 3: VIDEO ACTIVE FRAME RESTART"
            severity failure;

        report "PASS TEST 3: FRAME RESTART";


        ------------------------------------------------
        -- TEST 4: RESET DURING OPERATION
        ------------------------------------------------

        -- Move away from coordinate 0,0

        wait until rising_edge(clk_pixel);
        wait for 1 ns;

        assert unsigned(pixel_x) = 1
            report "FAIL TEST 4: PRE-RESET POSITION"
            severity failure;

        rst <= '0';

        wait until rising_edge(clk_pixel);
        wait for 1 ns;

        assert unsigned(pixel_x) = 0
            report "FAIL TEST 4: HORIZONTAL RESET"
            severity failure;

        assert unsigned(pixel_y) = 0
            report "FAIL TEST 4: VERTICAL RESET"
            severity failure;

        rst <= '1';

        report "PASS TEST 4: RESET DURING OPERATION";


        ------------------------------------------------
        -- ALL TESTS PASSED
        ------------------------------------------------

        report "================================";
        report "ALL TESTS PASSED";
        report "================================";

        sim_done <= true;
        wait;

    end process;

end Behavioral;
