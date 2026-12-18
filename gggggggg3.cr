
struct Registers
  def initialize; end

  {% for name in %w(a f b c d e h l pc sp) %}
  {% bits = (8*name.size).id %}
  @{{ name.id }} : UInt{{bits}} = UInt{{bits}}.new(0)
  @[AlwaysInline]
  def {{name.id}}_p : Pointer(UInt{{bits}})
  pointerof(@{{name.id}})
  end
  {% end %}

  property a, b, c, d, e, h, l, f, pc, sp
  
  {% for high, low in {"a"=>"f", "b"=>"c", "d"=>"e", "h"=>"l"} %}
  def {{high.id}}{{low.id}} : UInt16
  @{{high.id}}.to_u16 << 8 | {{low.id}}.to_u16
  end
  def {{high.id}}{{low.id}}=(val : UInt16) : Nil
  @{{high.id}} = (val >> 8).to_u8
  @{{low.id}} = (val & 0xFF).to_u8
  end
  {% end %}

  {% for name, idx in %w(z n h c) %}
  def flag_{{name.id}} : Bool
    @f.bit({{7-idx}}) == 1
  end
  def flag_{{name.id}}=(val : Bool) : Nil
    @f &= (0xf0 ^ 1<<{{7-idx}})
    @f |= 1<<{{7-idx}} if val
  end
  {% end %}
end

struct MemoryBus
  getter memory : Bytes = Bytes.new(0x10000, 0_u8)
  def read(addr : UInt16) : UInt8
    check_index_out_of_bounds(addr) { raise IndexError.new }
    memory[addr]
  end
  def write(addr : UInt16, val : UInt8) : Nil
    check_index_out_of_bounds(addr) { raise IndexError.new }
    memory[addr] = val
  end

  def inc(addr : UInt16) : Nil
    check_index_out_of_bounds(addr) { raise IndexError.new }
    memory[addr] &+= 1
  end

  def if : UInt8
    check_index_out_of_bounds(0xFF0F) { raise IndexError.new }
    memory[0xFF0F]
  end

  def if(bit : Int, off : Bool = false) : UInt8
    check_index_out_of_bounds(0xFF0F) { raise IndexError.new }
    if off
      memory[0xFF0F] &= ~(1 << bit)
    else
      memory[0xFF0F] |= (1 << bit)
    end
  end

  def ie : UInt8
    check_index_out_of_bounds(0xFFFF) { raise IndexError.new }
    memory[0xFFFF]
  end

  def ie(bit : Int, off : Bool = false) : UInt8
    check_index_out_of_bounds(0xFFFF) { raise IndexError.new }
    if off
      memory[0xFFFF] &= ~(1 << bit)
    else
      memory[0xFFFF] |= (1 << bit)
    end
  end

  # crystal/src/indexable.cr 997行からコピペ
  private def check_index_out_of_bounds(index, &)
    size = memory.size
    index += size if index < 0
    if 0 <= index < size
      index
    else
      yield
    end
  end
end

struct Cpu
  @reg = Registers.new
  @bus = MemoryBus.new
  addr : UInt16
  @pc_overwrote : Bool = false
  @ime : Bool = false
  # @pending : Bool = false
  # @rest : Bool = false
  @ime_on : Bool = false
  def cycle
    # divided register
    @bus.inc(0xFF04)
    #TIMA
    if @bus.read(0xFF07_u16).bits_set?(0x4)
      if @bus.read(0xFF05_u16) == 0xFF
        @bus.write(0xFF05_u16, @bus.read(0xFF06_u16))
        @bus.if(2)
      else
        @bus.inc(0xFF05)
      end
    end
  end

  def ei : Nil
    @ime_on = true
  end

  def di : Nil
    @ime = false
  end

  def step : Nil
    if @ime && (interrupt = (@bus.ie & @bus.if & 0x1F)) != 0
      if interrupt.bit(2) == 1
        push @reg.pc_p
        di
        @bus.if(2, true)
        @reg.pc = 0x0050_u16
      end
      return
    end
    if @ime_on
      @ime_on = false
      @ime = true
    end
    decode @bus.read(@reg.pc)
    @reg.pc &+= 1 unless pc_overwrote?
  end
  def pc_overwrote! : Nil
    @pc_overwrote = true
  end
  def pc_overwrote? : Bool
    pc_ow = @pc_overwrote
    @pc_overwrote = false
    pc_ow
  end
  def decode(byte : UInt8) : Nil
    case byte
    when 0x01
      @reg.c = @bus.read(@reg.pc &+ 1)
      @reg.b = @bus.read(@reg.pc &+ 2)
      @reg.pc &+= 2
      puts "ld (bc), n16"
    when 0x02
      @bus.write @reg.bc, @reg.a
      puts "ld (bc), a"
    when 0x03
      @reg.bc &+= 1
    when 0x04
      inc @reg.b_p
      puts "inc b"
    when 0x05
      dec @reg.b_p
      puts "dec b"
    when 0x06
      @reg.b = @bus.read(@reg.pc &+ 1)
      @reg.pc &+= 1
      puts "ld b, n8"
    when 0x07
      @reg.f = 0
      @reg.a = @reg.a.rotate_left(1)
      @reg.flag_c = @reg.a.bit(0) == 1
      puts "rlca"
    when 0x8
      addr = @bus.read(@reg.pc &+ 2).to_u16 << 8 | @bus.read(@reg.pc &+ 1)
      @bus.write(addr&+1, (@reg.sp >> 8).to_u8)
      @bus.write(addr, (@reg.sp & 0xFF).to_u8)
      @reg.pc &+= 2
      puts "ld a16, sp"
    when 0x09
      @reg.flag_n = false
      @reg.flag_h = (@reg.hl & 0xfff) &+ (@reg.bc & 0xfff) > 0xfff
      @reg.flag_c = @reg.bc > UInt16::MAX - @reg.hl
      @reg.hl &+= @reg.bc
      puts "add hl, bc"
    when 0x0A
      @reg.a = @bus.read(@reg.bc)
      puts "ld a, (bc)"
    when 0x0B
      @reg.bc &-= 1
      puts "dec bc"
    when 0x0C
      inc @reg.c_p
      puts "inc c"
    when 0x0D
      dec @reg.c_p
      puts "dec c"
    when 0x0E
      @reg.c = @bus.read(@reg.pc &+ 1)
      @reg.pc &+= 1
      puts "ld c"
    when 0x0F
      @reg.f = 0
      @reg.flag_c = @reg.a.bit(0) == 1
      @reg.a = @reg.a.rotate_right(1)
      puts "rrca"
    when 0x10
      puts "stop"
    when 0x11
      @reg.e = @bus.read(@reg.pc &+= 1)
      @reg.d = @bus.read(@reg.pc &+= 1)
      puts "ld de, n16"
    when 0x12
      @bus.write @reg.de, @reg.a
      puts "ld (de), a"
    when 0x13
      @reg.de &+= 1
      puts "inc de"
    when 0x18
      @reg.pc &+= 1+@bus.read(@reg.pc &+ 1).to_i8!
      puts "jr e8"
    when 0x3E
      @reg.a = @bus.read(@reg.pc &+ 1)
      @reg.pc &+= 1
      puts "ld a, n8"
    when 0xEA
      addr = @bus.read(@reg.pc &+ 2).to_u16 << 8 | @bus.read(@reg.pc &+ 1)
      @bus.write(addr, @reg.a)
      @reg.pc &+= 2
      puts "ld a16, a"
    when 0xC9
      pop @reg.pc_p
      puts "ret"
    when 0xCD
      addr = @bus.read(@reg.pc &+ 2).to_u16 << 8 | @bus.read(@reg.pc &+ 1)
      @reg.pc &+= 3
      push @reg.pc_p
      @reg.pc = addr
      pc_overwrote!
      puts "call a16"
    when 0xD9
      pop @reg.pc_p
      @ime = true
      puts "reti"
    when 0xF3
      di
      puts "DI"
    when 0xFB
      ei
      puts "EI"
    end
  end
  
  private def inc(target_p : Pointer(UInt8)) : Nil
    target_p.value &+= 1
    @reg.flag_z = target_p.value == 0
    @reg.flag_n = false
    @reg.flag_h = target_p.value & 0x0F == 0
  end
  private def dec(target_p : Pointer(UInt8)) : Nil
    target_p.value &-= 1
    @reg.flag_z = target_p.value == 0
    @reg.flag_n = true
    @reg.flag_h = target_p.value.bits_set?(0x0f)
  end
  private def add(target_p : Pointer(UInt8), source_p : Pointer(UInt8)) : Nil
    @reg.flag_n = false
    @reg.flag_h = (target_p.value&0xf) + (source_p.value&0xf) > 0xf
    @reg.flag_c = source.value > UInt8::MAX - target_p.value
    target_p.value &+= source_p.value
    @reg.flag_z = target_p.value == 0
  end
  private def push(source_p : Pointer(UInt16)) : Nil
    @bus.write(@reg.sp &-= 1, (source_p.value >> 8).to_u8!)
    @bus.write(@reg.sp &-= 1, source_p.value.to_u8!)
  end
  private def pop(source_p : Pointer(UInt16)) : Nil
    addr = @bus.read(@reg.sp&+1).to_u16 << 8 | @bus.read(@reg.sp)
    source_p.value = addr
    pc_overwrote!
    @reg.sp &+= 2
  end
end

def puts_(*objects, io : IO = STDOUT)
  objects.each do |obj|
    if obj.is_a?(UInt8)
      STDOUT <<  (sprintf "0x%02X ", obj)
    elsif obj.is_a?(UInt16)
      STDOUT <<  (sprintf "0x%04X ", obj)
    else
      STDOUT << "#{obj} "
    end
  end
  STDOUT << "\n"
end
