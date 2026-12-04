
import 'package:google_mobile_ads/google_mobile_ads.dart';

class InterstitialAdManager {
  static InterstitialAd? _interstitialAd;

  static void loadAd() {
    InterstitialAd.load(
      adUnitId: 'ca-app-pub-3940256099942544/1033173712',
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitialAd = ad;
        },
        onAdFailedToLoad: (error) {
          print('ERRORE ADMOB');
          print('Code: ${error.code}');
          print('Message: ${error.message}');
          print('Domain: ${error.domain}');

          _interstitialAd = null;
        },
      ),
    );
  }

  static void showAd() {
    if (_interstitialAd == null) {
      loadAd();
      return;
    }

    _interstitialAd!.fullScreenContentCallback =
        FullScreenContentCallback(
          onAdDismissedFullScreenContent: (ad) {
            ad.dispose();
            _interstitialAd = null;
            loadAd(); // Carica la prossima pubblicità
          },
          onAdFailedToShowFullScreenContent: (ad, error) {
            ad.dispose();
            _interstitialAd = null;
            loadAd();
          },
        );

    _interstitialAd!.show();
    _interstitialAd = null;
  }
}
