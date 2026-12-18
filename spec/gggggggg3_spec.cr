require "spec"
require "../gggggggg3"

describe Registers do
  it "initializes the registers to zero" do
    reg = Registers.new

    {reg.af, reg.bc, reg.de, reg.hl, reg.pc, reg.sp}.should eq(
      {0_u16, 0_u16, 0_u16, 0_u16, 0_u16, 0_u16}
    )
  end

  {% for registers in [{:af, :a, :f}, {:bc, :b, :c}, {:de, :d, :e}, {:hl, :h, :l}] %}
    it "splits {{ registers[0].id }} into its high and low bytes" do
      reg = Registers.new
      reg.{{ registers[0].id }} = 0xAB40_u16

      reg.{{ registers[1].id }}.should eq(0xAB_u8)
      reg.{{ registers[2].id }}.should eq(0x40_u8)
    end

    it "combines the high and low bytes into {{ registers[0].id }}" do
      reg = Registers.new
      reg.{{ registers[1].id }} = 0x12_u8
      reg.{{ registers[2].id }} = 0xC0_u8

      reg.{{ registers[0].id }}.should eq(0x12C0_u16)
    end
  {% end %}

  it "stores pc and sp independently" do
    reg = Registers.new
    reg.pc = 0x1234_u16
    reg.sp = 0xFFFE_u16

    reg.pc.should eq(0x1234_u16)
    reg.sp.should eq(0xFFFE_u16)
  end

  {% for register in %w(a f b c d e h l) %}
    it "updates {{ register.id }} through its pointer" do
      reg = Registers.new
      reg.{{ register.id }} = 0x12_u8
      pointer = reg.{{ register.id }}_p

      pointer.value.should eq(0x12_u8)
      pointer.value = 0xAB_u8

      reg.{{ register.id }}.should eq(0xAB_u8)
    end
  {% end %}

  {% for flag_and_mask in [{:flag_z, 0x80_u8}, {:flag_n, 0x40_u8}, {:flag_h, 0x20_u8}, {:flag_c, 0x10_u8}] %}
    it "reads {{ flag_and_mask[0].id }} from its bit in f" do
      reg = Registers.new
      reg.f = {{ flag_and_mask[1] }}
      reg.{{ flag_and_mask[0].id }}.should be_true

      reg.f = 0xF0_u8 ^ {{ flag_and_mask[1] }}
      reg.{{ flag_and_mask[0].id }}.should be_false
    end

    it "sets only the {{ flag_and_mask[0].id }} bit" do
      reg = Registers.new
      reg.f = 0xF0_u8 ^ {{ flag_and_mask[1] }}
      original = reg.f

      reg.{{ flag_and_mask[0].id }} = true

      reg.f.should eq(original | {{ flag_and_mask[1] }})
    end

    it "clears only the {{ flag_and_mask[0].id }} bit" do
      reg = Registers.new
      reg.f = 0xF0_u8

      reg.{{ flag_and_mask[0].id }} = false

      reg.f.should eq(0xF0_u8 ^ {{ flag_and_mask[1] }})
    end
  {% end %}
end

describe MemoryBus do
  # it "initializes all 64 KiB to zero" do
  #   MemoryBus.new.memory.should eq(Bytes.new(0x10000))
  # end

  it "reads and writes across the full 16-bit address range" do
    bus = MemoryBus.new
    bus.write(0x0000_u16, 0x12_u8)
    bus.write(0x8000_u16, 0x34_u8)
    bus.write(0xFFFF_u16, 0x56_u8)

    bus.read(0x0000_u16).should eq(0x12_u8)
    bus.read(0x8000_u16).should eq(0x34_u8)
    bus.read(0xFFFF_u16).should eq(0x56_u8)
  end

  it "overwrites only the addressed byte" do
    bus = MemoryBus.new
    expected = bus.memory.dup
    bus.write(0x8000_u16, 0x12_u8)
    bus.write(0x8000_u16, 0xAB_u8)

    expected[0x8000] = 0xAB_u8
    bus.memory.should eq(expected)
  end
end

# Give the specs control over the CPU's initial registers and memory.
struct Cpu
  def initialize(@reg : Registers, @bus : MemoryBus)
  end

  def registers : Registers
    @reg
  end
end

describe Cpu do
  it "fetches the opcode and immediate operand from PC" do
    registers = Registers.new
    registers.pc = 0x04_u16
    registers.sp = 0x10_u16
    bus = MemoryBus.new
    bus.write(0x04_u16, 0x06_u8) # LD B, n8
    bus.write(0x05_u16, 0x42_u8)
    bus.write(0x10_u16, 0x0E_u8) # LD C, n8
    cpu = Cpu.new(registers, bus)

    cpu.step

    cpu.registers.b.should eq(0x42_u8)
    cpu.registers.pc.should eq(0x06_u16)
    cpu.registers.sp.should eq(0x10_u16)
  end

  it "loads the little-endian immediate into BC" do
    bus = MemoryBus.new
    bus.write(0_u16, 0x01_u8) # LD BC, n16
    bus.write(1_u16, 0x34_u8)
    bus.write(2_u16, 0x12_u8)
    cpu = Cpu.new(Registers.new, bus)

    cpu.step

    cpu.registers.bc.should eq(0x1234_u16)
    cpu.registers.pc.should eq(3_u16)
  end

  it "stores SP at two consecutive addresses in little-endian order" do
    registers = Registers.new
    registers.sp = 0x1234_u16
    bus = MemoryBus.new
    bus.write(0_u16, 0x08_u8) # LD (a16), SP
    bus.write(1_u16, 0x10_u8)
    bus.write(2_u16, 0x80_u8)
    cpu = Cpu.new(registers, bus)

    cpu.step

    {bus.read(0x8010_u16), bus.read(0x8011_u16)}.should eq({0x34_u8, 0x12_u8})
    cpu.registers.pc.should eq(3_u16)
  end

  {% for rotation in [
    {"RLCA", 0x07_u8, 0x0310_u16, 0x0400_u16},
    {"RRCA", 0x0F_u8, 0xC010_u16, 0x0100_u16},
  ] %}
    it "{{ rotation[0].id }} copies the outgoing bit to carry and clears Z, N, and H" do
      registers = Registers.new
      registers.af = 0x81E0_u16
      bus = MemoryBus.new
      bus.write(0_u16, {{ rotation[1] }})
      cpu = Cpu.new(registers, bus)

      cpu.step

      cpu.registers.af.should eq({{ rotation[2] }})
    end

    it "{{ rotation[0].id }} clears carry when the outgoing bit is zero" do
      registers = Registers.new
      registers.af = 0x02F0_u16
      bus = MemoryBus.new
      bus.write(0_u16, {{ rotation[1] }})
      cpu = Cpu.new(registers, bus)

      cpu.step

      cpu.registers.af.should eq({{ rotation[3] }})
    end
  {% end %}

  it "CALL jumps to the little-endian immediate address" do
    registers = Registers.new
    registers.pc = 0x1234_u16
    registers.sp = 0xD000_u16
    bus = MemoryBus.new
    bus.write(0x1234_u16, 0xCD_u8) # CALL n16
    bus.write(0x1235_u16, 0x78_u8)
    bus.write(0x1236_u16, 0x56_u8)
    cpu = Cpu.new(registers, bus)

    cpu.step

    cpu.registers.pc.should eq(0x5678_u16)
  end

  it "CALL pushes the address after the instruction in little-endian order" do
    registers = Registers.new
    registers.pc = 0x1234_u16
    registers.sp = 0xD000_u16
    bus = MemoryBus.new
    bus.write(0x1234_u16, 0xCD_u8) # CALL n16
    bus.write(0x1235_u16, 0x78_u8)
    bus.write(0x1236_u16, 0x56_u8)
    cpu = Cpu.new(registers, bus)

    cpu.step

    cpu.registers.sp.should eq(0xCFFE_u16)
    {bus.read(0xCFFE_u16), bus.read(0xCFFF_u16)}.should eq({0x37_u8, 0x12_u8})
  end

  it "RET resumes at the exact address popped from the stack" do
    registers = Registers.new
    registers.pc = 0x5678_u16
    registers.sp = 0xCFFE_u16
    bus = MemoryBus.new
    bus.write(0x5678_u16, 0xC9_u8) # RET
    bus.write(0xCFFE_u16, 0x37_u8)
    bus.write(0xCFFF_u16, 0x12_u8)
    cpu = Cpu.new(registers, bus)

    cpu.step

    cpu.registers.sp.should eq(0xD000_u16)
    cpu.registers.pc.should eq(0x1237_u16)
  end

  it "updates half carry and carry independently and preserves zero on ADD HL, BC" do
    {
      {0x0FFF_u16, 0x0001_u16, 0x1000_u16, 0xA0_u8},
      {0xF000_u16, 0x1000_u16, 0x0000_u16, 0x90_u8},
    }.each do |hl, bc, expected_hl, expected_flags|
      registers = Registers.new
      registers.hl = hl
      registers.bc = bc
      registers.f = 0xF0_u8
      cpu = Cpu.new(registers, MemoryBus.new)

      cpu.decode(0x09_u8)

      {cpu.registers.hl, cpu.registers.f}.should eq({expected_hl, expected_flags})
    end
  end

  {% for instruction in [{:b, 0x04_u8, 0x05_u8}, {:c, 0x0C_u8, 0x0D_u8}] %}
    it "sets half carry on INC {{ instruction[0].id }} across a nibble boundary" do
      registers = Registers.new
      registers.{{ instruction[0].id }} = 0x2F_u8
      registers.f = 0xD0_u8
      cpu = Cpu.new(registers, MemoryBus.new)

      cpu.decode({{ instruction[1] }})

      {cpu.registers.{{ instruction[0].id }}, cpu.registers.f}.should eq({0x30_u8, 0x30_u8})
    end

    it "sets half carry on DEC {{ instruction[0].id }} across a nibble boundary" do
      registers = Registers.new
      registers.{{ instruction[0].id }} = 0x20_u8
      registers.f = 0x90_u8
      cpu = Cpu.new(registers, MemoryBus.new)

      cpu.decode({{ instruction[2] }})

      {cpu.registers.{{ instruction[0].id }}, cpu.registers.f}.should eq({0x1F_u8, 0x70_u8})
    end
  {% end %}

  it "fetches an immediate operand across the 16-bit PC boundary" do
    registers = Registers.new
    registers.pc = 0xFFFF_u16
    bus = MemoryBus.new
    bus.write(0xFFFF_u16, 0x3E_u8) # LD A, n8
    bus.write(0x0000_u16, 0x42_u8)
    cpu = Cpu.new(registers, bus)

    cpu.step

    cpu.registers.a.should eq(0x42_u8)
    cpu.registers.pc.should eq(0x0001_u16)
  end

  it "stores A through DE at a 16-bit address" do
    registers = Registers.new
    registers.a = 0xA5_u8
    bus = MemoryBus.new
    bus.write(0x0000_u16, 0x11_u8) # LD DE, n16
    bus.write(0x0001_u16, 0xCD_u8)
    bus.write(0x0002_u16, 0xAB_u8)
    bus.write(0x0003_u16, 0x12_u8) # LD (DE), A
    bus.write(0x0004_u16, 0x3E_u8) # LD A, n8
    bus.write(0x0005_u16, 0x00_u8)
    cpu = Cpu.new(registers, bus)

    3.times { cpu.step }

    cpu.registers.de.should eq(0xABCD_u16)
    bus.read(0xABCD_u16).should eq(0xA5_u8)
    cpu.registers.a.should eq(0_u8)
    cpu.registers.pc.should eq(0x0006_u16)
  end

  it "jumps backward relative to the address after the operand" do
    registers = Registers.new
    registers.pc = 0x0100_u16
    bus = MemoryBus.new
    bus.write(0x0100_u16, 0x18_u8) # JR e8
    bus.write(0x0101_u16, 0xFC_u8) # -4
    cpu = Cpu.new(registers, bus)

    cpu.step

    cpu.registers.pc.should eq(0x00FE_u16)
  end
end
