import 'package:flutter_test/flutter_test.dart';
import 'package:web2dock/platform/favicon_resolver.dart';

void main() {
  group('FaviconResolver HTML & Manifest parsing', () {
    test('extracts apple-touch-icon and PNG icons for jjba.lol-style SPAs', () {
      const html = '''
        <head>
          <link rel="icon" type="image/png" href="/favicon-64.png" />
          <link rel="manifest" href="/manifest.webmanifest" />
          <link rel="apple-touch-icon" href="/apple-touch-icon.png" />
        </head>
      ''';
      final base = Uri.parse('https://jjba.lol/');
      final icons = FaviconResolver.extractIconCandidatesFromHtml(html, base);

      expect(icons.first, 'https://jjba.lol/apple-touch-icon.png');
      expect(icons, contains('https://jjba.lol/favicon-64.png'));
      expect(
        FaviconResolver.extractManifestUrlFromHtml(html, base),
        'https://jjba.lol/manifest.webmanifest',
      );
    });

    test('skips CSS preload tags and SVG icons while prioritizing raster PNGs', () {
      const html = '''
        <link rel="preload stylesheet" href="/vp-icons.css" as="style">
        <link rel="icon" href="/favicon.svg">
        <link rel="icon" href="/fmhy.ico">
        <link rel="apple-touch-icon" href="/pwa_icon.png" sizes="192x192">
      ''';
      final base = Uri.parse('https://fmhy.net/');
      final icons = FaviconResolver.extractIconCandidatesFromHtml(html, base);

      expect(icons.first, 'https://fmhy.net/pwa_icon.png');
      expect(icons, isNot(contains('https://fmhy.net/vp-icons.css')));
      expect(icons, isNot(contains('https://fmhy.net/favicon.svg')));
      expect(icons, contains('https://fmhy.net/fmhy.ico'));
    });

    test('extracts target host from Google S2, gstatic, and DuckDuckGo URLs', () {
      expect(
        FaviconResolver.extractHost(
          'https://www.google.com/s2/favicons?domain=www.jjba.lol&sz=128',
        ),
        'jjba.lol',
      );
      expect(
        FaviconResolver.extractHost(
          'https://icons.duckduckgo.com/ip3/weebtube.cc.ico',
        ),
        'weebtube.cc',
      );
      expect(
        FaviconResolver.extractHost(
          'https://t2.gstatic.com/faviconV2?url=https://fmhy.net&size=128',
        ),
        'fmhy.net',
      );
    });

    test('parses raster icons from Web App Manifest sorted by preferred size', () {
      const manifest = '''
      {
        "name": "Example",
        "icons": [
          {"src": "/icon.svg", "type": "image/svg+xml"},
          {"src": "/icon-64.png", "sizes": "64x64", "type": "image/png"},
          {"src": "/icon-192.png", "sizes": "192x192", "type": "image/png"}
        ]
      }
      ''';
      final icons = FaviconResolver.extractIconCandidatesFromManifest(
        manifest,
        Uri.parse('https://jjba.lol/manifest.webmanifest'),
      );
      expect(icons, [
        'https://jjba.lol/icon-192.png',
        'https://jjba.lol/icon-64.png',
      ]);
    });
  });
}
