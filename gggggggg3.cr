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

end
