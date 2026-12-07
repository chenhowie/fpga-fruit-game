`timescale 1ns/1ps
package fruit_rules;
    localparam [1:0] CLASSIC = 0, ARCADE = 1, ZEN = 2;
    localparam [2:0] POWER_NONE = 0, POWER_ICE = 1, POWER_DOUBLE = 2,
                     POWER_RAIN = 3, POWER_SHIELD = 4, POWER_GOLD = 5;
    localparam [8:0] LAUNCH_Y = 510;

    // Profile numbers are shared by the spawner and the trajectory ROM.
    localparam [2:0] FLIGHT_22 = 0, FLIGHT_24 = 1, FLIGHT_25 = 2,
                     FLIGHT_26 = 3, FLIGHT_27 = 4, FLIGHT_28 = 5;

    function automatic [4:0] flight_steps(input [2:0] profile);
        case (profile)
            FLIGHT_22: flight_steps = 22;
            FLIGHT_24: flight_steps = 24;
            FLIGHT_25: flight_steps = 25;
            FLIGHT_26: flight_steps = 26;
            FLIGHT_27: flight_steps = 27;
            default:   flight_steps = 28;
        endcase
    endfunction

    function automatic [5:0] body_radius(input [1:0] kind, input is_bomb);
        body_radius = is_bomb || kind < 2 ? 6'd22 : 6'd30;
    endfunction

    function automatic [5:0] body_diagonal(input [1:0] kind, input is_bomb);
        body_diagonal = is_bomb || kind < 2 ? 6'd34 : 6'd46;
    endfunction

    function automatic [5:0] hit_radius(input [1:0] kind, input is_bomb);
        hit_radius = kind == 0 && !is_bomb ? 6'd26 : body_radius(kind,is_bomb);
    endfunction

    function automatic [5:0] hit_diagonal(input [1:0] kind);
        hit_diagonal = kind == 0 ? 6'd42 : body_diagonal(kind,1'b0);
    endfunction
endpackage
