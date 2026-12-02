module falldet (
    input clk,
    input btn_s1,
    input btn_s2,
    input data_ready,
    input signed [15:0] ax, ay, az,

    output reg fall_detected,
    output [5:0] led_n
);
    wire rst_n;
    assign rst_n = btn_s1;

    assign led_n = ~{6{fall_detected}};

    //standard magnitude calc
    //wire [31:0] ax_sq = ax * ax;
    //wire [31:0] ay_sq = ay*ay;
    //wire [31:0] az_sq = az*az;
    //wire [31:0] mag  = ax_sq + ay_sq + az_sq;

    //localparam FREEFALL_THRESHOLD  = 32'd6_039_797; //0.6 * 4096 LSB sq
    //localparam IMPACT_THRESHOLD = 32'd100_000_000; // approx 2.5 * 4096

    // Assuming ax, ay, az are declared as: wire signed [15:0] ax, ay, az;
    wire [15:0] abs_ax = ax[15] ? (~ax + 16'd1) : ax;
    wire [15:0] abs_ay = ay[15] ? (~ay + 16'd1) : ay;
    wire [15:0] abs_az = az[15] ? (~az + 16'd1) : az;

    wire [17:0] mag = abs_ax + abs_ay + abs_az;

    localparam [17:0] FREEFALL_THRESHOLD = 18'd4900;  // 0.6g * 4096 LSB/g
    localparam [17:0] IMPACT_THRESHOLD   = 18'd15000; // 2.5g * 4096 LSB/g (axis-aligned)
    localparam [17:0] NEAR_LO = 18'd6000, NEAR_HI = 18'd16000;

    //sample rate
    localparam [7:0]
    FF_SAMPLE = 8'd3,
    IMPACT_TIMEOUT = 8'd75,
    STILL_TIME = 8'd100;

    reg [7:0] counter;

    //state declaration
    reg [2:0] state;

    localparam [2:0]
    IDLE = 0,
    FREEFALL = 1,
    IMPACT = 2,
    SETTLE = 3,
    ALARM = 4;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            fall_detected <= 0;
            counter <= 0;
        end else if (!btn_s2) begin              // clear alarm
            state <= IDLE;
            fall_detected <= 1'b0;
            counter <= 8'd0;
        end else if (data_ready) begin
            case (state)
                IDLE: begin
                    if (mag < FREEFALL_THRESHOLD) begin 
                        state <= FREEFALL;
                        counter <= 8'b1;
                    end
                end
                FREEFALL: begin
                    if (mag < FREEFALL_THRESHOLD) begin     
                        if (counter >= FF_SAMPLE - 8'd1) begin
                            state <= IMPACT;
                            counter <= 8'b0;
                        end else counter <= counter + 8'b1;
                    end else begin
                        state <= IDLE;
                    end
                end
                IMPACT: begin //prepare for impact
                    
                    if (mag >= IMPACT_THRESHOLD) begin
                        state <= SETTLE;
                        counter <= 8'b0;
                    end else if (counter >= IMPACT_TIMEOUT) begin
                        state <= IDLE;
                        counter <= 8'd0;
                    end else counter <= counter + 8'b1;
                end
                SETTLE: begin
                    if (mag > NEAR_LO && mag < NEAR_HI) begin
                        counter <= counter + 8'b1;
                        if (counter >= STILL_TIME) state<= ALARM;
                    end else counter <= 0;
                end
                ALARM: begin
                    fall_detected <= 1'b1;
                end
            endcase
        end
    end


endmodule
