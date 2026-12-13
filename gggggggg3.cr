def bool2u8(val : Bool) : UInt8
  val.to_unsafe.to_u8
end

struct Registers
  def initialize; end

  {% for name in %w(a b c d e h l f) %}
  def {{name.id}} : UInt8; @{{name.id}}; end
  def {{name.id}}=(val : UInt8) : Nil; @{{name.id}}=val; end
  {% end %}
  
  {% for high, low in {"b"=>"c", "d"=>"e"} %}
  def {{high.id}}{{low.id}} : UInt16
  @{{high.id}}.to_u16 << 8 | {{low.id}}.to_u16
  end
  def {{high.id}}{{low.id}}=(val : UInt16) : Nil
  @{{high.id}} = (val >> 8).to_u8
  @{{low.id}} = (val & 0xFF).to_u8
  end
  {% end %}

  {% for name in ["pc", "sp"] %}
  def {{name.id}} : UInt16; @{{name.id}}; end
  def {{name.id}}=(val_16 : UInt16) : Nil; @{{name.id}}=val_16; end
  {% end %}

  {% for name, idx in ["z", "n", "c", "h"] %}
  def flag_{{name.id}} : Bool
    @f.bit(7-{{idx}}) == 1
  end
  def flag_{{name.id}}=(val : Bool) : Nil
    @f.bit(7-{{idx}}) == bool2u8(val)
  end
  {% end %}
end

struct MemoryBus
end
