/// Spam rejection. Recharge/promo/OTP/request/failure texts return `true`
/// before parsing.
library;

final RegExp _nonTransactionRe = RegExp(
  r'\b(?:'
  // 1. Telecom Recharge: confirmations, promos, plans, validity, data packs
  r'recharge (?:of|for|plan|pack|offer|done|successful|processed|is|credited|with|now|soon|your|immediately)|'
  r'recharge.*(?:successful|done|processed|validity|number|mobile|prepaid)|'
  r'successful recharge|recharge successful|recharge done|'
  r'recharge ending|recharge will end|recharge expires|recharge expired|plan expires|plan expiring|'
  r'validity expires|validity expiring|validity ending|pack expires|pack expiring|pack will expire|'
  r'please recharge|plz recharge|to continue services|to enjoy unlimited|plan has expired|'
  r'data pack|daily data|talktime|unlimited 5g|prepaid account|'
  r'for your (?:jio|airtel|vi|vodafone|idea|bsnl) (?:number|mobile)|'
  r'on (?:your )?(?:jio|airtel|vi|vodafone|idea|bsnl) (?:number|mobile)|'
  r'(?:jio|airtel|vi|bsnl) prepaid|'
  r'benefits:[ \t\n\x0B\f\r]*[0-9]|'
  // 2. Bill due / Payment due reminders / Statements
  r'is due|due date|due on|bill generated|bill due|overdue|payment reminder|reminder:|total due|min due|minimum due|'
  r'bill of (?:rs|inr|₹)|bill amount of|pay before|pay your bill|outstanding bill|'
  r'outstanding amount|payable amount|amount payable|minimum amount due|total amount due|'
  r'statement for|statement generated|statement is generated|e-statement|'
  // 3. OTP & Security verification codes
  r'otp\b|one time password|verification code|security code|secret code|do not share|'
  r'is your code|auth code|use code [0-9]|pin for txn|'
  // 4. Marketing promos, Loan offers, Rewards, Gamification, Lottery, Referral & Investment spam
  r'pre-approved|pre approved|loan offer|apply for loan|instant loan|personal loan of|personal loan|'
  r'eligible for .*?(?:loan|credit)|loan sanctioned|approved loan|get a loan|quick cash|instant cash|'
  r'zero paperwork|instant disbursal|'
  r'convert (?:your )?(?:recent )?spend|convert to emi|into (?:easy )?emis|into [0-9]+ (?:easy )?emis|'
  r'credit limit of|limit (?:has been )?increased|limit enhancement|credit limit upgrade|increased to (?:rs|inr|₹)|'
  r'win up to|stand a chance to win|congratulations you won|congratulations!|congratulations\b|'
  r'claim (?:your )?(?:reward|cashback|bonus|gift|prize)|claim now|'
  r'flat off|supercoins|reward points|coins credited|coins earned|free delivery|shop for|save extra|enjoy flat|use code|'
  r'scratch card|scratch now|tap to scratch|mystery reward|mystery box|spin the wheel|spin to win|spin now|jackpot|unlocked (?:a )?(?:reward|mystery)|'
  r'cashback waiting for you|cashback offer|special offer|'
  r'refer and earn|refer & earn|invite and earn|invite & earn|refer a friend|'
  r'voucher of (?:rs|inr|₹)|'
  r'received[ \t\n\x0B\f\r]*(?:a |the )?(?:rs\.?|inr|₹)?[ \t\n\x0B\f\r]*[0-9,.]*[ \t\n\x0B\f\r]*cashback[ \t\n\x0B\f\r]*voucher|(?:win|won|claim|earn|grab|get)[ \t\n\x0B\f\r]*.*voucher|voucher[ \t\n\x0B\f\r]*(?:of|worth|credited|added|received)|(?:credited|received|added)[ \t\n\x0B\f\r]*.*?voucher|'
  r'invest in|invest rs|start investing|trade now|'
  r'e-kyc|kyc update|kyc pending|kyc blocked|kyc suspended|account blocked|account suspended|'
  r'electricity.*disconnected|disconnected tonight|power.*disconnected|'
  r'fastag|toll.*due|challan|parivahan|'
  // 5. Payment requests & Collect requests & Pending/Initiated (not completed payments)
  r'requesting payment|requested payment|payment request|has requested|collect request|money request|request received|'
  r'approve request|autopay request|mandate request|request to pay|request of (?:rs|inr|₹)|'
  r'pay now or decline|approve or decline|approve before|requested from you|requested approval|'
  r'approval request|tap to approve|approve in app|'
  r'upi lite top-up|lite top-up|towards upi lite|'
  r'requested\b|standing instruction|mandate created|mandate paused|mandate revoked|autopay scheduled|auto-pay scheduled|autopay reminder|auto-pay reminder|upcoming autopay|upcoming auto-pay|upcoming debit|upcoming mandate|mandate reminder|'
  r'pre-debit|pre debit|predebit|pre-transaction notification|'
  r'\bpending\b|\binitiated\b|in progress|processing payment|\bprocessing\b|scheduled for|scheduled on|scheduled to be (?:debited|deducted|charged)|due to be (?:debited|deducted|charged)|'
  r'will be debited|will be deducted|will be charged|will be credited|'
  // 6. Failed, Declined, Blocked & Attempted transactions
  r'attempted (?:txn|transaction)|blocked by bank|was blocked|blocked due to|'
  r'failed|declined|unsuccessful|cancelled|canceled|could not be processed|timed out|aborted|rejected|'
  // 7. Orders & Deliveries & Security/Auth (not payment transfers)
  r'out for delivery|order placed|order confirmed|item dispatched|shipment|tracking id|'
  r'refund initiated|refund will reflect|'
  r'logged in from|login alert|device registered|pin reset|linked successfully'
  r')\b',
  caseSensitive: false,
);

/// True if [text] is a non-transaction message.
bool isNonTransaction(String text) {
  final t = text.trim();
  final lc = t.toLowerCase();
  if (lc.contains('mandate created') &&
      (lc.contains('debited') ||
          lc.contains('credited') ||
          lc.contains('deducted') ||
          lc.contains('charged'))) {
    return false;
  }
  return _nonTransactionRe.hasMatch(t);
}
