`timescale 1ns/1ps


module iic_controller_tb;
	reg clk;
	reg rst;
	reg [6:0]slave_addr;
	reg [7:0]data;
	wire sda;
	wire scl;
	
	//DUT
	iic_controller dut(
		.clk(clk),
		.rst(rst),
		.slave_addr(slave_addr),
		.data(data),
		.sda(sda),
		.scl(scl)
		);
	//Clock Generation
	initial clk = 0;
	always begin
		#5 clk = ~clk; //100MHz clock
	end
	
	
	//Simple slave model as SDA id bidirectional
	reg sda_slave_drive;
	reg sda_slave_data;
	//tristate logic for sda (to know who controls sda)
	assign sda = (sda_slave_drive)? sda_slave_data: 1'bz; // logic: send direct slave data when drive is active
	
	integer bitcount;
	reg ack_phase;
	
	//initialize
	initial begin
		sda_slave_drive = 0;
		sda_slave_data = 0;
		bitcount = 0;
		ack_phase = 0;
		
	end
	
	//count bits
	always@(negedge scl)begin
		if(!ack_phase)begin
			bitcount = bitcount + 1;
			if(bitcount == 8)begin
				ack_phase = 1;
				bitcount = 0;
			end
			
		end
		else ack_phase = 0;
	end
	
	
	  always @(*) begin
        sda_slave_drive = ack_phase; // drive low during ACK slot
        sda_slave_data  = 1'b0;
    end
	 
	 //stimulus
	 initial begin
		rst = 1;
		slave_addr = 7'h60;
		data = 8'h69;
		
		#20 rst =0;
		
		#20000;
		$display("Simulation finished at time %0t", $time);
        $finish;
	 end
	  always @(dut.state)
        $display("t=%0t : state=%0d, bit_counter=%0d, ack=%0d, scl=%b, sda=%b",
                  $time, dut.state, dut.bit_counter, dut.ack_received, scl, sda);

	
endmodule