import 'dart:convert';

import 'dlt.dart';
import 'parser.dart';

/// A parsed capture with provenance.
class ParsedTransaction {
  final ParsedPayment payment;

  /// Sender ID, trimmed + uppercased (sender IDs are case-noisy).
  final String sender;

  /// Capture timestamp, epoch millis (carrier or device clock).
  final int timestampMs;

  /// Deterministic content key over amount|direction|merchant|ref (FNV-1a 64).
  final int contentHash;

  const ParsedTransaction({
    required this.payment,
    required this.sender,
    required this.timestampMs,
    required this.contentHash,
  });

  @override
  bool operator ==(Object other) =>
      other is ParsedTransaction &&
      other.payment == payment &&
      other.sender == sender &&
      other.timestampMs == timestampMs &&
      other.contentHash == contentHash;

  @override
  int get hashCode => Object.hash(payment, sender, timestampMs, contentHash);
}

/// Hard input cap in bytes.
const int maxBodyBytes = maxInputBytes;

/// Max batch size.
const int maxBatchItems = 10000;

/// Resolves the issuing bank name from TRAI DLT 6-character sender ID headers
/// (e.g. "AD-HDFCBK-T" -> "HDFC", "VM-ICICIB" -> "ICICI", "BZ-SBIINB-T" -> "SBI").
String? resolveBankFromSender(String sender) {
  final clean = sender.trim().toUpperCase();
  final idx = clean.indexOf('-');
  final String core;
  if (idx != -1) {
    final remainder = clean.substring(idx + 1);
    final nextDash = remainder.indexOf('-');
    core = nextDash != -1 ? remainder.substring(0, nextDash) : remainder;
  } else {
    core = clean;
  }

  if (core.contains('HDFC')) return 'HDFC';
  if (core.contains('SBI')) return 'SBI';
  if (core.contains('ICICI')) return 'ICICI';
  if (core.contains('AXIS')) return 'Axis';
  if (core.contains('KOTAK') || core.contains('KBANK')) return 'Kotak';
  if (core.contains('PNB')) return 'PNB';
  if (core.contains('BOB')) return 'BOB';
  if (core.contains('CANARA') ||
      core.contains('CANBNK') ||
      core.contains('CANRAB')) {
    return 'Canara Bank';
  }
  if (core.contains('UNIONB') || core.contains('UBI')) return 'Union Bank';
  if (core.contains('IDFC') || core.contains('FIRSTB')) return 'IDFC';
  if (core.contains('INDUS') || core.contains('INDSIN')) return 'IndusInd';
  if (core.contains('FED')) return 'Federal Bank';
  if (core.contains('YESB')) return 'Yes Bank';
  if (core.contains('INDBNK') || core.contains('INDIAB')) return 'Indian Bank';
  if (core.contains('BOIND') || core.contains('BOITXN')) return 'Bank of India';
  if (core.contains('CBI') || core.contains('CENTBK')) {
    return 'Central Bank of India';
  }
  if (core.contains('RBL') || core.contains('RATNAK')) return 'RBL';
  if (core.contains('ONECRD') || core.contains('FPLONE')) return 'OneCard';
  if (core.contains('SCAPIA')) return 'Scapia';
  return null;
}

/// Sender-aware parse.
ParsedTransaction? parse(String smsBody, String sender, int timestampMs) {
  if (utf8.encode(smsBody).length > maxBodyBytes ||
      isPromotionalSender(sender)) {
    return null;
  }

  // Generic promo guard: WhatsApp/Telegram promo "50 credited to wallet/cashback"
  // without banking anchor.
  final lc = smsBody.toLowerCase();
  final senderLc = sender.toLowerCase();
  final isMessagingSender =
      senderLc.contains('whatsapp') || senderLc.contains('telegram');
  final looksCredited = lc.contains('credited');
  final hasPromo = lc.contains('wallet') ||
      lc.contains('cashback') ||
      lc.contains('reward') ||
      lc.contains('supercoin') ||
      lc.contains('voucher');
  if (isMessagingSender && looksCredited && hasPromo) {
    final hasAnchor = smsBody.contains('UPI') ||
        smsBody.contains('UTR') ||
        smsBody.contains('Ref') ||
        lc.contains('a/c') ||
        lc.contains('bal');
    if (!hasAnchor) {
      return null;
    }
  }

  var payment = parseUpiNotification(smsBody);
  if (payment == null) return null;

  final senderNorm = sender.trim().toUpperCase();

  if (payment.bankName == null) {
    final bank = resolveBankFromSender(senderNorm);
    if (bank != null) {
      payment = payment.copyWith(bankName: bank);
    }
  }

  final hash = contentHash(payment);
  return ParsedTransaction(
    payment: payment,
    sender: senderNorm,
    timestampMs: timestampMs,
    contentHash: hash,
  );
}

/// Batch drain for SMS backlogs: order kept, items past [maxBatchItems] return null.
List<ParsedTransaction?> parseBatch(List<(String, String, int)> items) {
  final out = <ParsedTransaction?>[];
  for (var i = 0; i < items.length; i++) {
    if (i < maxBatchItems) {
      final (body, sender, ts) = items[i];
      out.add(parse(body, sender, ts));
    } else {
      out.add(null);
    }
  }
  return out;
}

/// Deterministic FNV-1a content hash over amount|direction|merchant|ref.
///
/// Uses [BigInt] internally and masks to 52 bits so the result is exact on
/// both 64-bit native VMs and JavaScript (53-bit safe integers) without using
/// `ByteData.setInt64` or >53-bit integer literals.
int contentHash(ParsedPayment p) {
  final mask64 = (BigInt.one << 64) - BigInt.one;
  var h = BigInt.parse('cbf29ce484222325', radix: 16);
  final prime = BigInt.from(0x100000001b3);

  void feedByte(int b) {
    h = (h ^ BigInt.from(b & 0xff)) & mask64;
    h = (h * prime) & mask64;
  }

  var amount = BigInt.from(p.amountPaise);
  final byteMask = BigInt.from(0xff);
  for (var i = 0; i < 8; i++) {
    feedByte((amount & byteMask).toInt());
    amount = amount >> 8;
  }

  feedByte(0x7c); // '|'
  feedByte(p.isIncome ? 1 : 0);
  feedByte(0x7c); // '|'

  for (final b in utf8.encode(p.merchant.toLowerCase())) {
    feedByte(b);
  }

  feedByte(0x7c); // '|'

  final ref = p.upiRef;
  if (ref != null) {
    for (final b in utf8.encode(ref.toLowerCase())) {
      feedByte(b);
    }
  }

  return h.toUnsigned(52).toInt();
}
