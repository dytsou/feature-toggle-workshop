# Expected health_center count for user_001..user_100.
# Same bucketing as OpenFlagr 1.2.4 pkg/entity/distribution.go:
# CRC-32/IEEE of the flag ID string, continued over the entity ID, modulo 1000.
# Each distribution percent occupies percent*10 consecutive buckets, in the
# order given on stdin (variantID order when the caller sorted that way).
# Input lines: "<variantKey>\t<percent>". Prints one integer.

function xor32(a, b,    r, bit) {
  r = 0
  bit = 1
  while (a > 0 || b > 0) {
    if ((a % 2) != (b % 2)) r += bit
    a = int(a / 2)
    b = int(b / 2)
    bit *= 2
  }
  return r
}

function bitnot32(n) { return xor32(n, 4294967295) }

function crc_init(    i, c, k) {
  if (crc_ready) return
  for (i = 0; i < 256; i++) {
    c = i
    for (k = 0; k < 8; k++) {
      if (c % 2 == 1) c = xor32(int(c / 2), 3988292384)
      else c = int(c / 2)
    }
    crc_tab[i] = c
  }
  ORD_S = ""
  for (i = 1; i <= 255; i++) ORD_S = ORD_S sprintf("%c", i)
  crc_ready = 1
}

function crc_update(crc, s,    i, n, b) {
  crc_init()
  crc = bitnot32(crc)
  n = length(s)
  for (i = 1; i <= n; i++) {
    b = index(ORD_S, substr(s, i, 1))
    crc = xor32(crc_tab[xor32(crc % 256, b)], int(crc / 256))
  }
  return bitnot32(crc)
}

function bucket_of(entity) {
  return crc_update(crc_update(0, salt), entity) % 1000
}

BEGIN { FS = "\t"; n = 0; salt = salt "" }
{
  if ($1 == "" || $2 == "") next
  n++
  key[n] = $1
  percent[n] = $2 + 0
}
END {
  if (n == 0 || salt == "") exit 1
  accum = 0
  for (i = 1; i <= n; i++) {
    accum += percent[i] * 10
    acc[i] = accum
  }
  count = 0
  for (u = 1; u <= 100; u++) {
    entity = sprintf("user_%03d", u)
    target = bucket_of(entity) + 1
    chosen = ""
    for (i = 1; i <= n; i++) {
      if (acc[i] >= target) {
        chosen = key[i]
        break
      }
    }
    if (chosen == "health_center") count++
  }
  print count
}
