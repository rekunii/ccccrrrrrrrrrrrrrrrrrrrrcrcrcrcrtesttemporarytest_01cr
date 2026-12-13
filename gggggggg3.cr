
struct Registers
  def initialize; end

  {% for name in %w(a b c d e h l f) %}
  @{{ name.id }} : UInt8 = 0_u8
  {% end %}
  @pc : UInt16 = 0_u16
  @sp : UInt16 = 0_u16

  property a, b, c, d, e, h, l, f
  
  {% for high, low in {"a"=>"f", "b"=>"c", "d"=>"e", "h"=>"l"} %}
  def {{high.id}}{{low.id}} : UInt16
  @{{high.id}}.to_u16 << 8 | {{low.id}}.to_u16
  end
  def {{high.id}}{{low.id}}=(val : UInt16) : Nil
  @{{high.id}} = (val >> 8).to_u8
  @{{low.id}} = (val & 0xFF).to_u8
  end
  {% end %}

  property pc, sp

  {% for name, idx in ["z", "n", "h", "c"] %}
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
end
