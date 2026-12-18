require "spec"
require "../gggggggg3"

struct Cpu
  def initialize(@bus : MemoryBus, pc : UInt16, sp : UInt16)
    @reg.pc = pc
    @reg.sp = sp
  end
end

private def interrupt_cpu(*, enabled : UInt8 = 0_u8, requested : UInt8 = 0_u8)
  bus = MemoryBus.new
  bus.write(0xFFFF_u16, enabled)
  bus.write(0xFF0F_u16, requested)
  {Cpu.new(bus, 0x0150_u16, 0xD000_u16), bus}
end

describe Cpu do
  describe "interrupts" do
    it "leaves IF and IE alone on an idle cycle" do
      cpu, bus = interrupt_cpu

      cpu.cycle

      bus.if.should eq(0_u8)
      bus.ie.should eq(0_u8)
    end

    it "requests a timer interrupt on overflow even when IE and IME are off" do
      cpu, bus = interrupt_cpu(requested: 0x08_u8)
      bus.write(0xFF05_u16, 0xFF_u8) # TIMA
      bus.write(0xFF06_u16, 0x37_u8) # TMA
      bus.write(0xFF07_u16, 0x05_u8) # Enable the timer at its fastest rate.

      # Allow time for the first increment and a delayed reload.
      32.times do
        cpu.cycle
        break if bus.if.bits_set?(0x04_u8)
      end

      bus.read(0xFF05_u16).should eq(0x37_u8)
      bus.if.should eq(0x0C_u8)
      bus.ie.should eq(0_u8)
    end

    it "pushes the next PC and clears only the timer request when it accepts it" do
      cpu, bus = interrupt_cpu(enabled: 0x04_u8, requested: 0x08_u8)
      bus.write(0x0150_u16, 0x04_u8) # INC B
      bus.write(0x0151_u16, 0x04_u8) # INC B
      cpu.ei
      cpu.step

      # A request raised after the last cycle is visible at the next fetch.
      bus.if(2)
      cpu.step

      cpu.@reg.pc.should eq(0x0050_u16)
      cpu.@reg.sp.should eq(0xCFFE_u16)
      cpu.@reg.b.should eq(1_u8)
      bus.read(0xCFFE_u16).should eq(0x51_u8)
      bus.read(0xCFFF_u16).should eq(0x01_u8)
      bus.if.should eq(0x08_u8)
      bus.ie.should eq(0x04_u8)
    end

    it "executes the next instruction when the timer request is masked in IE" do
      cpu, bus = interrupt_cpu(enabled: 0x01_u8, requested: 0x04_u8)
      bus.write(0x0150_u16, 0x04_u8) # INC B
      bus.write(0x0151_u16, 0x04_u8) # INC B
      cpu.ei
      cpu.step
      cpu.step

      cpu.@reg.pc.should eq(0x0152_u16)
      cpu.@reg.sp.should eq(0xD000_u16)
      cpu.@reg.b.should eq(2_u8)
      bus.if.should eq(0x04_u8)
    end

    it "does not dispatch a masked timer request when VBlank is pending" do
      cpu, bus = interrupt_cpu(enabled: 0x01_u8, requested: 0x05_u8)
      bus.write(0x0150_u16, 0x04_u8) # INC B
      cpu.ei
      cpu.step
      cpu.step

      cpu.@reg.pc.should_not eq(0x0050_u16)
      bus.if.bits_set?(0x04_u8).should be_true
      bus.ie.should eq(0x01_u8)
    end

    it "ignores a timer request cleared between cycle and step" do
      cpu, bus = interrupt_cpu(enabled: 0x04_u8, requested: 0x04_u8)
      bus.write(0x0150_u16, 0x04_u8) # INC B
      bus.write(0x0151_u16, 0x04_u8) # INC B
      cpu.ei
      cpu.step
      cpu.cycle

      bus.if(2, true)
      cpu.step

      cpu.@reg.pc.should eq(0x0152_u16)
      cpu.@reg.sp.should eq(0xD000_u16)
      cpu.@reg.b.should eq(2_u8)
      bus.if.should eq(0_u8)
    end

    it "executes exactly one instruction after EI before accepting a pending request" do
      cpu, bus = interrupt_cpu(enabled: 0x04_u8, requested: 0x04_u8)
      bus.write(0x0150_u16, 0xFB_u8) # EI
      bus.write(0x0151_u16, 0x04_u8) # INC B
      bus.write(0x0152_u16, 0x04_u8) # INC B

      cpu.step
      cpu.step
      cpu.@reg.pc.should eq(0x0152_u16)
      cpu.@reg.sp.should eq(0xD000_u16)

      cpu.step

      cpu.@reg.pc.should eq(0x0050_u16)
      cpu.@reg.b.should eq(1_u8)
      bus.read(0xCFFE_u16).should eq(0x52_u8)
      bus.read(0xCFFF_u16).should eq(0x01_u8)
    end

    it "cancels EI's scheduled enable when the next instruction is DI" do
      cpu, bus = interrupt_cpu(enabled: 0x04_u8, requested: 0x04_u8)
      bus.write(0x0150_u16, 0xFB_u8) # EI
      bus.write(0x0151_u16, 0xF3_u8) # DI
      bus.write(0x0152_u16, 0x04_u8) # INC B

      3.times { cpu.step }

      cpu.@reg.pc.should eq(0x0153_u16)
      cpu.@reg.sp.should eq(0xD000_u16)
      cpu.@reg.b.should eq(1_u8)
      bus.if.should eq(0x04_u8)
    end

    it "disables an already enabled IME as soon as DI completes" do
      cpu, bus = interrupt_cpu(enabled: 0x04_u8)
      bus.write(0x0150_u16, 0x04_u8) # INC B
      bus.write(0x0151_u16, 0xF3_u8) # DI
      bus.write(0x0152_u16, 0x04_u8) # INC B
      cpu.ei
      cpu.step
      cpu.step

      bus.if(2)
      cpu.step

      cpu.@reg.pc.should eq(0x0153_u16)
      cpu.@reg.sp.should eq(0xD000_u16)
      cpu.@reg.b.should eq(2_u8)
      bus.if.should eq(0x04_u8)
    end

    it "accepts a pending request before fetching the instruction at the RETI destination" do
      cpu, bus = interrupt_cpu(enabled: 0x04_u8, requested: 0x04_u8)
      bus.write(0x0150_u16, 0xD9_u8) # RETI
      bus.write(0xD000_u16, 0x00_u8)
      bus.write(0xD001_u16, 0x02_u8)
      bus.write(0x0200_u16, 0x04_u8) # INC B

      cpu.step
      cpu.@reg.pc.should eq(0x0200_u16)
      cpu.@reg.sp.should eq(0xD002_u16)

      cpu.step

      cpu.@reg.pc.should eq(0x0050_u16)
      cpu.@reg.sp.should eq(0xD000_u16)
      cpu.@reg.b.should eq(0_u8)
      bus.if.should eq(0_u8)
    end
  end
end
