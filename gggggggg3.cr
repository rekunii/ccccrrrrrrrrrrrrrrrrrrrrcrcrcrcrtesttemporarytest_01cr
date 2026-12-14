
struct Registers
  def initialize; end

  {% for name in %w(a f b c d e h l) %}
  @{{ name.id }} : UInt8 = 0_u8
  def {{name.id}}_p : Pointer(UInt8)
  pointerof(@{{name.id}})
  end
  {% end %}
  @pc : UInt16 = 0_u16
  @sp : UInt16 = 0_u16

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
  getter memory : Bytes = Bytes.new(0x20, 0xFF_u8)
  def read(addr : UInt16) : UInt8
    check_index_out_of_bounds(addr) { raise IndexError.new }
    memory[addr]
  end
  def write(addr : UInt16, val : UInt8) : Nil
    check_index_out_of_bounds(addr) { raise IndexError.new }
    memory[addr] = val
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
  def step
    decode @bus.read(@reg.sp)
    @reg.pc &+= 1
  end
  def decode(byte : UInt8) 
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
      @reg.a.rotate_left(1)
      @reg.f = @reg.a & 1
      puts "rlca"
    when 0x8
      @bus.write(@bus.read(@reg.pc &+ 1), (@reg.sp >> 16).to_u8)
      @bus.write(@bus.read(@reg.pc &+ 2), (@reg.sp & 0xFF).to_u8)
      @reg.pc &+= 2
      puts "ld a16, sp"
    when 0x09
      @reg.hl &+= @reg.bc
      puts "add hl, bc"
      @reg.flag_n = false
      # @reg.flag_h = @reg.hl == 0
      # @reg.flag_c = @reg.hl == 0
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
      @reg.f = @reg.a & 1
      @reg.a.rotate_right(1)
      puts "rrca"
    when 0x10
      puts "stop"
    when 0x11
      @reg.e = @bus.read(@reg.pc &+ 1)
      @reg.d = @bus.read(@reg.pc &+ 2)
      @reg.pc &+= 2
      puts "ld de, n16"
    when 0x12
      @bus.write @reg.de, @reg.a
      puts "ld (de), a"
    when 0x13
      @reg.de &+= 1
      puts "inc de"
    end
  end
  
  private def inc(target_p : Pointer(UInt8))
    target_p.value &+= 1
    @reg.flag_z = target_p.value == 0
    @reg.flag_n = false
    @reg.flag_h = target_p.value == 0x10
  end
  private def dec(target_p : Pointer(UInt8))
    target_p.value &-= 1
    @reg.flag_z = target_p.value == 0
    @reg.flag_n = true
    @reg.flag_h = target_p.value == 0x0F
  end
end
