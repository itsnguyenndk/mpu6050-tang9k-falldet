module falldet (
    input clk,
    input btn_s1,
    input btn_s2,
    input data_ready,
    input signed [15:0] ax, ay, az,

    output reg fall_detected, //active low
    output [5:0] led_n
);
    wire rst_n;
    assign rst_n = btn_s1;

    assign led_n = {3'b111, ~{state}};

    //manhattan magnitude calculation
    wire [15:0] abs_ax = ax[15] ? (~ax + 16'd1) : ax;
    wire [15:0] abs_ay = ay[15] ? (~ay + 16'd1) : ay;
    wire [15:0] abs_az = az[15] ? (~az + 16'd1) : az;

    wire [17:0] mag = (abs_ax + abs_ay + abs_az);

    //applying balancing coefficient
    localparam [7:0] SCALE_FACTOR = 187; // 187/2^8 ~ 0.73
    
    wire [25:0] mag_prod = mag * SCALE_FACTOR;
    wire [17:0] mag_scaled = mag_prod [25:8]; //divide by 2^8 aka shifting 8 bits to the right

    localparam [17:0] FREEFALL_THRESHOLD = 18'd2048;  // 0.5g * 4096 LSB/g 
    localparam [17:0] IMPACT_THRESHOLD   = 18'd16500; // 4g * 4096 LSB/g (approx only)
    localparam [17:0] NEAR_LO = 18'd3000, NEAR_HI = 18'd5250; // account for plus/minus 27% error

    //timer
    localparam [7:0]
    FF_TIME = 8'd30,
    IMPACT_TIMEOUT = 8'd120,
    STILL_TIME = 8'd100;

    reg [7:0] counter;

    //state declaration
    reg [2:0] state;

    localparam [2:0]
    IDLE = 0,   //000
    FREEFALL = 1, //001
    IMPACT = 2, //010
    SETTLE = 3, //011
    ALARM = 4; //100

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            fall_detected <= 1'b1; //active low
            counter <= 0;
        end else if (!btn_s2) begin              // clear alarm
            state <= IDLE;
            fall_detected <= 1'b1; //active low
            counter <= 8'd0;
        end else if (data_ready) begin
            case (state)
                IDLE: begin
                    if (mag_scaled < FREEFALL_THRESHOLD) begin 
                        state <= FREEFALL;
                    end
                end
                FREEFALL: begin
                    if (mag_scaled < FREEFALL_THRESHOLD) begin     
                        if (counter >= FF_TIME) begin
                            state <= IMPACT;
                            counter <= 8'b0;
                        end else counter <= counter + 8'b1;
                    end else begin
                        state <= IDLE;
                    end
                end
                IMPACT: begin //prepare for impact
                    
                    if (mag_scaled >= IMPACT_THRESHOLD) begin
                        state <= SETTLE;
                        counter <= 8'b0;
                    end else if (counter >= IMPACT_TIMEOUT) begin
                        state <= IDLE;
                        counter <= 8'd0;
                    end else counter <= counter + 8'b1;
                end
                SETTLE: begin
                    if (mag_scaled > NEAR_LO && mag_scaled < NEAR_HI) begin
                        counter <= counter + 8'b1;
                        if (counter >= STILL_TIME) state<= ALARM;
                    end else counter <= 0; 
                end
                ALARM: begin
                    fall_detected <= 1'b0;
                end
            endcase
        end
    end


endmodule
