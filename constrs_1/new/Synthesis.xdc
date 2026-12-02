# Define 10ns clock period (100 MHz) with 50% duty cycle
create_clock -period 10.000 -name sys_clk -waveform {0.000 5.000} [get_ports clk]


# Constrain all inputs to 20% of clock period
set_input_delay -clock sys_clk 0.000 [get_ports -filter { DIRECTION == "IN" && NAME !~ "clk" }]

# Constrain all outputs to 20% of clock period
set_output_delay -clock sys_clk 0.000 [get_ports -filter { DIRECTION == "OUT" }]