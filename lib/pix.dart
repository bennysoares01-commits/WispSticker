// Gera o codigo Pix copia e cola (BR Code / EMV) com CRC16
String _f(String id, String v) =>
    '$id${v.length.toString().padLeft(2, '0')}$v';

String pixPayload({required String key, required String name,
    required String city, required double amount, String txid = 'WISPSTICKER'}) {
  final mai = _f('00', 'br.gov.bcb.pix') + _f('01', key);
  final add = _f('05', txid);
  var p = _f('00', '01') + _f('26', mai) + _f('52', '0000') +
      _f('53', '986') + _f('54', amount.toStringAsFixed(2)) +
      _f('58', 'BR') + _f('59', name) + _f('60', city) + _f('62', add) + '6304';
  var crc = 0xFFFF;
  for (final b in p.codeUnits) {
    crc ^= b << 8;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) & 0xFFFF : (crc << 1) & 0xFFFF;
    }
  }
  return p + crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}
