require "benchmark"

aaaa = Array(Int16 | UInt8 | UInt16).new(2000)

2000.times do
  r = rand(11)
  if r >= 7
    aaaa << rand(0_u8..UInt8::MAX).to_u8!
  elsif r >= 3
    aaaa << rand(0_u16..UInt16::MAX).to_u16!
  else
    aaaa << rand(Int16::MIN..Int16::MAX).to_i16!
  end
end

Benchmark.ips do |bm|
  bm.report "A" do
    aaaa.each do |aa|
      puts_ aa
    end
  end
  bm.report "B" do
    aaaa.each do |aa|
      puts_2 aa
    end
  end
  bm.report "C" do
    aaaa.each do |aa|
      puts_3 aa
    end
  end

  bm.report "C_2" do
    aaaa.each do |aa|
      print (String.build do |io|
        puts_3 aa, io: io
      end)
    end
  end
end

def puts_(*objects)
  objects.each do |obj|
    if obj.is_a?(UInt8)
      printf "0x%02X ", obj
    elsif obj.is_a?(UInt16)
      printf "0x%04X ", obj
    else
      print "#{obj} "
    end
  end
  print "\n"
end

def puts_2(*objects)
  puts(
   String.build do |io|
    objects.each do |obj|
      if obj.is_a?(UInt8)
        io <<  (sprintf "0x%02X ", obj)
      elsif obj.is_a?(UInt16)
        io <<  (sprintf "0x%04X ", obj)
      else
        io << "#{obj} "
      end
    end
  end)
end

def puts_3(*objects, io : IO = STDOUT)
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

def puts_4(*objects)
  args = Array(UInt8 | UInt16).new
  str = String.build do |io|
    objects.each do |obj|
      if obj.is_a?(UInt8)
        io << "0x%02X "
        args << obj
      elsif obj.is_a?(UInt16)
        io << "0x%04X "
        args << obj
      else
        io << "#{obj} "
      end
    end
  end
  str_final = String.build do |io|
    String::Formatter(typeof(args)).new(str.rstrip, args, io).format
  end
  puts str_final
end

# crystal run --release bm.cr --

#   A   6.56  (152.33ms) (± 4.05%)  104kB/op   2.21× slower
#   B  13.88  ( 72.02ms) (± 4.61%)  690kB/op   1.04× slower
#   C  14.49  ( 68.99ms) (± 3.64%)  284kB/op        fastest
# C_2  13.95  ( 71.66ms) (± 5.89%)  659kB/op   1.04× slower

# 速いのはC
# Aはメモリ割り当ては優位
# B == C_2 文字列として取り出す
