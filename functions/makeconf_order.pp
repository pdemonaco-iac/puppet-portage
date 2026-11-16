# @summary Orders make.conf keys so each variable precedes the keys that reference it.
#
# Portage expands `${NAME}` and `$NAME` in make.conf in file order, so a
# referenced variable must be written first. Keys are emitted in declaration
# (hash) order except where a reference requires otherwise (stable topological
# sort). Self-references refer to earlier config layers and are ignored; in a
# cycle the first remaining key in declaration order is emitted.
#
# @api private
#
# @param config
#   The make.conf hash.
#
# @return [Array[String]] The keys in render order.
function portage::makeconf_order(Hash $config) >> Array[String] {
  $keys = $config.keys
  $deps = $keys.reduce({}) |$memo, $key| {
    $text = $config[$key] ? { Array => join($config[$key], ' '), default => String($config[$key]) }
    $refs = $text.split(/\$\{?/)[1, -1].map |$part| { $part.match(/\A[A-Za-z_][A-Za-z0-9_]*/) }
    .filter |$m| { $m =~ NotUndef }
    .map |$m| { $m[0] }
    $memo + { $key => $refs.unique.filter |$ref| { $ref != $key and $ref in $keys } }
  }
  $keys.reduce([]) |$order, $_step| {
    $remaining = $keys - $order
    $ready = $remaining.filter |$key| { ($deps[$key] - $order).empty }
    $order + [$ready.empty ? { true => $remaining[0], default => $ready[0] }]
  }
}
