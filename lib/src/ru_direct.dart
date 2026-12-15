/// Готовый список «Российские банки и магазины — мимо VPN» для раздельного
/// туннелирования. Такие приложения проверяют, включён ли VPN, и сверяют
/// IP-адрес; исключённые из туннеля, они работают напрямую с российским IP.
/// Отмечаются только установленные; лишние имена ни на что не влияют.
const ruDirectPreset = <String>{
  // Банки и платежи
  'ru.sberbankmobile',
  'com.idamob.tinkoff.android',
  'ru.vtb24.mobilebanking.android',
  'ru.alfabank.mobile.android',
  'ru.gazprombank.android.mobilebank.app',
  'ru.rosbank.android',
  'ru.raiffeisen.rmobile',
  'ru.psbank.mobile',
  'ru.pochtabank.pochtaapp',
  'ru.sovcombank.halvacard',
  'ru.mkb.mobile',
  'ru.ozon.fintech.finance',
  'ru.yoo.money',
  'ru.nspk.mirpay',
  'ru.nspk.sbpay',
  // Магазины и доставка
  'ru.ozon.app.android',
  'com.wildberries.ru',
  'com.avito.android',
  'ru.beru.android',
  'ru.megamarket.marketplace',
  'ru.samokat.mobile',
  'ru.foodfox.client',
  'ru.vkusvill',
  'ru.perekrestok.app',
  'ru.lenta.lentochka',
  // Госуслуги, налоги, связь
  'ru.rostel',
  'ru.fns.lkfl',
  'com.gnivts.selfemployed',
  'ru.oneme.app',
  'ru.mts.mymts',
  'ru.megafon.mlk',
  'ru.beeline.services',
  'ru.tele2.mytele2',
  'ru.vk.store',
};
