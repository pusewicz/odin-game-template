package shared

import "base:runtime"

@(private = "file")
LAYOUT_SEED :: 0xcbf29ce484222325
@(private = "file")
LAYOUT_PRIME :: 0x100000001b3
@(private = "file")
LAYOUT_MAX_DEPTH :: 24

layout_hash :: proc(type: typeid) -> u64 {
  hash := u64(LAYOUT_SEED)
  hash_type(&hash, type_info_of(type), 0)
  return hash
}

@(private = "file")
hash_number :: proc(hash: ^u64, value: u64) {
  for shift := uint(0); shift < 64; shift += 8 {
    hash^ = (hash^ ~ (value >> shift & 0xff)) * LAYOUT_PRIME
  }
}

@(private = "file")
hash_text :: proc(hash: ^u64, text: string) {
  hash_number(hash, u64(len(text)))
  for index in 0 ..< len(text) {
    hash^ = (hash^ ~ u64(text[index])) * LAYOUT_PRIME
  }
}

@(private = "file")
hash_type :: proc(hash: ^u64, info: ^runtime.Type_Info, depth: int) {
  if info == nil {
    return
  }
  assert(depth < LAYOUT_MAX_DEPTH, "The type is too deep for a layout hash")
  hash_number(hash, u64(info.size))
  hash_number(hash, u64(info.align))
  #partial switch type in info.variant {
  case ^runtime.Type_Info_Named:
    hash_text(hash, type.name)
    hash_type(hash, type.base, depth + 1)
  case ^runtime.Type_Info_Struct:
    for index in 0 ..< int(type.field_count) {
      hash_text(hash, type.names[index])
      hash_number(hash, u64(type.offsets[index]))
      hash_type(hash, type.types[index], depth + 1)
    }
  case ^runtime.Type_Info_Enum:
    for name, index in type.names {
      hash_text(hash, name)
      hash_number(hash, u64(type.values[index]))
    }
  case ^runtime.Type_Info_Union:
    for variant in type.variants {
      hash_type(hash, variant, depth + 1)
    }
  case ^runtime.Type_Info_Array:
    hash_type(hash, type.elem, depth + 1)
  case ^runtime.Type_Info_Enumerated_Array:
    hash_type(hash, type.index, depth + 1)
    hash_type(hash, type.elem, depth + 1)
  case ^runtime.Type_Info_Fixed_Capacity_Dynamic_Array:
    hash_type(hash, type.elem, depth + 1)
  case ^runtime.Type_Info_Slice:
    hash_type(hash, type.elem, depth + 1)
  case ^runtime.Type_Info_Dynamic_Array:
    hash_type(hash, type.elem, depth + 1)
  case ^runtime.Type_Info_Bit_Set:
    hash_type(hash, type.elem, depth + 1)
  case ^runtime.Type_Info_Procedure:
    hash_type(hash, type.params, depth + 1)
    hash_type(hash, type.results, depth + 1)
  case ^runtime.Type_Info_Parameters:
    for parameter in type.types {
      pointer, is_pointer := parameter.variant.(^runtime.Type_Info_Pointer)
      hash_type(hash, pointer.elem if is_pointer else parameter, depth + 1)
    }
  case ^runtime.Type_Info_Integer:
    hash_text(hash, "signed" if type.signed else "unsigned")
  case ^runtime.Type_Info_Float:
    hash_text(hash, "float")
  case ^runtime.Type_Info_Boolean:
    hash_text(hash, "boolean")
  }
}
