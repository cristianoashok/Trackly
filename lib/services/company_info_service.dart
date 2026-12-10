import 'dart:convert';
import 'package:http/http.dart' as http;

/// Plain-English company overview and key public facts shown inside a job's
/// details sheet so applicants know who the company is before calls/interviews.
class CompanyProfile {
  final String companyName;
  final String simpleDescription;
  final String? industry;
  final String? headquarters;
  final String? founded;
  final String? employees;
  final String? ticker;
  final String? sharePrice;
  final String? revenue;
  final String? netIncome;
  final String? sourceUrl;

  const CompanyProfile({
    required this.companyName,
    required this.simpleDescription,
    this.industry,
    this.headquarters,
    this.founded,
    this.employees,
    this.ticker,
    this.sharePrice,
    this.revenue,
    this.netIncome,
    this.sourceUrl,
  });

  bool get hasFacts =>
      industry != null ||
      headquarters != null ||
      founded != null ||
      employees != null ||
      sharePrice != null ||
      revenue != null ||
      netIncome != null;
}

/// Fetches concise, plain-language company background from public Wikipedia,
/// Wikidata, and public stock quotes (no API keys required), cached in memory.
class CompanyInfoService {
  static final Map<String, CompanyProfile> _memoryCache = {};
  static const Map<String, String> _headers = {
    'User-Agent': 'TracklyJobTracker/1.0 (https://github.com/trackly-app)',
    'Accept': 'application/json',
  };

  final http.Client _client;

  CompanyInfoService({http.Client? client}) : _client = client ?? http.Client();

  static void clearCache() => _memoryCache.clear();

  Future<CompanyProfile?> fetchCompanyProfile(String companyName) async {
    final cleanName = companyName.trim();
    if (cleanName.isEmpty) return null;
    final cacheKey = cleanName.toLowerCase();
    if (_memoryCache.containsKey(cacheKey)) {
      return _memoryCache[cacheKey];
    }

    // Each step is independent: one failed lookup no longer wipes the rest.
    final names = _nameVariants(cleanName);
    String description = '';
    String? wikiSummaryUrl;
    String? wikibaseId;
    String? shortWikiDesc;

    // 1. Wikipedia article (tries "ROCKWOOL Group", then "ROCKWOOL", ...).
    for (final name in names) {
      try {
        final title = await _searchWikipediaTitle(name);
        if (title == null) continue;
        final summaryUri = Uri.https(
          'en.wikipedia.org',
          '/api/rest_v1/page/summary/${Uri.encodeComponent(title)}',
        );
        final summaryResp = await _client
            .get(summaryUri, headers: _headers)
            .timeout(const Duration(seconds: 6));
        if (summaryResp.statusCode != 200) continue;
        final decoded = jsonDecode(summaryResp.body) as Map<String, dynamic>;
        if ((decoded['type'] as String?) == 'disambiguation') continue;
        final extract = (decoded['extract'] as String? ?? '').trim();
        if (extract.isEmpty) continue;
        shortWikiDesc = (decoded['description'] as String? ?? '').trim();
        wikibaseId = decoded['wikibase_item'] as String?;
        final contentUrls = decoded['content_urls'] as Map<String, dynamic>?;
        final desktop = contentUrls?['desktop'] as Map<String, dynamic>?;
        wikiSummaryUrl = desktop?['page'] as String?;
        description = _simplifySummary(extract);
        break;
      } catch (_) {}
    }

    // 2. Wikidata id, if Wikipedia didn't give one.
    if (wikibaseId == null) {
      for (final name in names) {
        try {
          wikibaseId = await _searchWikidataId(name);
          if (wikibaseId != null) break;
        } catch (_) {}
      }
    }

    // 2b. Wikidata knows the exact English Wikipedia article for the company
    // (e.g. ROCKWOOL Group -> "Rockwool"), so use it when search missed.
    if (description.isEmpty && wikibaseId != null) {
      try {
        final title = await _enwikiTitleFor(wikibaseId);
        if (title != null) {
          final summaryUri = Uri.https(
            'en.wikipedia.org',
            '/api/rest_v1/page/summary/${Uri.encodeComponent(title)}',
          );
          final summaryResp = await _client
              .get(summaryUri, headers: _headers)
              .timeout(const Duration(seconds: 6));
          if (summaryResp.statusCode == 200) {
            final decoded =
                jsonDecode(summaryResp.body) as Map<String, dynamic>;
            final extract = (decoded['extract'] as String? ?? '').trim();
            if (extract.isNotEmpty) {
              description = _simplifySummary(extract);
              final d = (decoded['description'] as String? ?? '').trim();
              if (d.isNotEmpty) shortWikiDesc ??= d;
              final contentUrls =
                  decoded['content_urls'] as Map<String, dynamic>?;
              final desktop = contentUrls?['desktop'] as Map<String, dynamic>?;
              wikiSummaryUrl = desktop?['page'] as String?;
            }
          }
        }
      } catch (_) {}
    }

    String? industry;
    String? headquarters;
    String? founded;
    String? employees;
    String? ticker;
    String? revenue;
    String? netIncome;
    String? sharePrice;

    if (wikibaseId != null) {
      try {
        final facts = await _fetchWikidataFacts(wikibaseId);
        industry = facts.industry;
        headquarters = facts.headquarters;
        founded = facts.founded;
        employees = facts.employees;
        ticker = facts.ticker;
        revenue = facts.revenue;
        netIncome = facts.netIncome;
        if (description.isEmpty && facts.description != null) {
          description = _capitalize(facts.description!);
        }
      } catch (_) {}
    }
    if (industry == null && shortWikiDesc != null && shortWikiDesc.isNotEmpty) {
      industry = _capitalize(shortWikiDesc);
    }

    // 3. Second free source when there is still no summary.
    if (description.isEmpty) {
      for (final name in names) {
        try {
          final ddg = await _fetchDuckDuckGoAbstract(name);
          if (ddg != null) {
            description = _simplifySummary(ddg.text);
            wikiSummaryUrl ??= ddg.url;
            break;
          }
        } catch (_) {}
      }
    }

    if (ticker != null && ticker.isNotEmpty) {
      try {
        sharePrice = await _fetchSharePrice(ticker);
      } catch (_) {}
    }

    if (description.isEmpty &&
        industry == null &&
        headquarters == null &&
        sharePrice == null) {
      return null;
    }

    final profile = CompanyProfile(
      companyName: cleanName,
      simpleDescription: description.isNotEmpty
          ? description
          : (industry ?? 'Company background available below.'),
      industry: industry,
      headquarters: headquarters,
      founded: founded,
      employees: employees,
      ticker: ticker,
      sharePrice: sharePrice,
      revenue: revenue,
      netIncome: netIncome,
      sourceUrl: wikiSummaryUrl,
    );
    _memoryCache[cacheKey] = profile;
    return profile;
  }

  /// English Wikipedia article title linked from a Wikidata item.
  Future<String?> _enwikiTitleFor(String qid) async {
    final uri = Uri.https('www.wikidata.org', '/w/api.php', {
      'action': 'wbgetentities',
      'ids': qid,
      'props': 'sitelinks',
      'sitefilter': 'enwiki',
      'format': 'json',
    });
    final resp = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) return null;
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final entities = decoded['entities'] as Map<String, dynamic>?;
    final entity = entities?[qid] as Map<String, dynamic>?;
    final sitelinks = entity?['sitelinks'] as Map<String, dynamic>?;
    final enwiki = sitelinks?['enwiki'] as Map<String, dynamic>?;
    final title = (enwiki?['title'] as String? ?? '').trim();
    return title.isEmpty ? null : title;
  }

  /// "ROCKWOOL Group" -> ["ROCKWOOL Group", "ROCKWOOL"]; strips legal and
  /// corporate suffixes so the plain brand name is also tried.
  static List<String> _nameVariants(String name) {
    final out = <String>[name];
    final stripped = name
        .replaceAll(
          RegExp(
            r'[,.]?\s+(group|inc|inc\.|llc|l\.l\.c\.|ltd|ltd\.|limited|corp|corp\.|corporation|co\.?|company|holdings?|plc|ag|se|sa|s\.a\.|a/s|gmbh|n\.v\.|nv|bv|pvt|private)\b\.?',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (stripped.isNotEmpty &&
        stripped.toLowerCase() != name.toLowerCase()) {
      out.add(stripped);
    }
    return out;
  }

  /// DuckDuckGo Instant Answer API (free, no key): short abstract, usually
  /// from Wikipedia, for well-known companies.
  Future<({String text, String? url})?> _fetchDuckDuckGoAbstract(
      String name) async {
    final uri = Uri.https('api.duckduckgo.com', '/', {
      'q': name,
      'format': 'json',
      'no_html': '1',
      'skip_disambig': '1',
    });
    final resp = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) return null;
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final text = (decoded['AbstractText'] as String? ?? '').trim();
    if (text.isEmpty) return null;
    final url = (decoded['AbstractURL'] as String? ?? '').trim();
    return (text: text, url: url.isEmpty ? null : url);
  }

  Future<String?> _searchWikipediaTitle(String companyName) async {
    final uri = Uri.https('en.wikipedia.org', '/w/api.php', {
      'action': 'query',
      'list': 'search',
      'srsearch': '$companyName company',
      'srlimit': '3',
      'format': 'json',
    });
    final resp = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) return null;
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final query = decoded['query'] as Map<String, dynamic>?;
    final results = query?['search'] as List<dynamic>? ?? const [];
    if (results.isEmpty) return null;

    final lowerCompany = companyName.toLowerCase();
    final firstWord = lowerCompany.split(RegExp(r'\s+')).first;
    for (final item in results.whereType<Map<String, dynamic>>()) {
      final title = (item['title'] as String? ?? '').trim();
      if (title.toLowerCase().contains(lowerCompany) ||
          lowerCompany.contains(title.toLowerCase())) {
        return title;
      }
    }
    // Fall back to the first result only if it at least names the brand.
    for (final item in results.whereType<Map<String, dynamic>>()) {
      final title = (item['title'] as String? ?? '').trim();
      if (firstWord.length >= 3 && title.toLowerCase().contains(firstWord)) {
        return title;
      }
    }
    return null;
  }

  Future<String?> _searchWikidataId(String companyName) async {
    final uri = Uri.https('www.wikidata.org', '/w/api.php', {
      'action': 'wbsearchentities',
      'search': companyName,
      'language': 'en',
      'limit': '3',
      'format': 'json',
    });
    final resp = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) return null;
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final results = decoded['search'] as List<dynamic>? ?? const [];
    if (results.isEmpty) return null;
    return (results.first as Map<String, dynamic>)['id'] as String?;
  }

  Future<({
    String? description,
    String? industry,
    String? headquarters,
    String? founded,
    String? employees,
    String? ticker,
    String? revenue,
    String? netIncome,
  })> _fetchWikidataFacts(String entityId) async {
    final uri = Uri.https('www.wikidata.org', '/w/api.php', {
      'action': 'wbgetentities',
      'ids': entityId,
      'props': 'descriptions|claims',
      'languages': 'en',
      'format': 'json',
    });
    final resp = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) {
      return (
        description: null,
        industry: null,
        headquarters: null,
        founded: null,
        employees: null,
        ticker: null,
        revenue: null,
        netIncome: null,
      );
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final entities = decoded['entities'] as Map<String, dynamic>?;
    final entity = entities?[entityId] as Map<String, dynamic>?;
    final descriptions = entity?['descriptions'] as Map<String, dynamic>?;
    final enDesc =
        (descriptions?['en'] as Map<String, dynamic>?)?['value'] as String?;
    final claims = entity?['claims'] as Map<String, dynamic>? ?? const {};

    final industryQ = _firstEntityIdClaim(claims['P452']);
    final hqQ = _firstEntityIdClaim(claims['P159']);
    final foundedYear = _extractYearClaim(claims['P571']);
    final employeesCount = _extractLatestQuantityClaim(claims['P1128']);
    final revenueAmount = _extractLatestQuantityClaim(claims['P2139']);
    final netIncomeAmount = _extractLatestQuantityClaim(claims['P2295']);
    final ticker = _extractTickerClaim(claims['P414']);

    // Resolve Q-IDs for industry & HQ labels in one single Wikidata call.
    final labelIds = [
      ?industryQ,
      ?hqQ,
    ];
    final labels = labelIds.isNotEmpty
        ? await _fetchEntityLabels(labelIds)
        : <String, String>{};

    return (
      description: enDesc,
      industry: industryQ != null ? _capitalizeOrNull(labels[industryQ]) : null,
      headquarters: hqQ != null ? labels[hqQ] : null,
      founded: foundedYear,
      employees: employeesCount != null
          ? _formatCompactCount(employeesCount.amount)
          : null,
      ticker: ticker,
      revenue: revenueAmount != null
          ? _formatCurrencyCompact(revenueAmount.amount, year: revenueAmount.year)
          : null,
      netIncome: netIncomeAmount != null
          ? _formatCurrencyCompact(
              netIncomeAmount.amount,
              year: netIncomeAmount.year,
            )
          : null,
    );
  }

  Future<Map<String, String>> _fetchEntityLabels(List<String> ids) async {
    final uri = Uri.https('www.wikidata.org', '/w/api.php', {
      'action': 'wbgetentities',
      'ids': ids.join('|'),
      'props': 'labels',
      'languages': 'en',
      'format': 'json',
    });
    final resp = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) return {};
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final entities = decoded['entities'] as Map<String, dynamic>? ?? const {};
    final out = <String, String>{};
    entities.forEach((id, data) {
      if (data is Map<String, dynamic>) {
        final labels = data['labels'] as Map<String, dynamic>?;
        final label = (labels?['en'] as Map<String, dynamic>?)?['value'] as String?;
        if (label != null && label.trim().isNotEmpty) {
          out[id] = label.trim();
        }
      }
    });
    return out;
  }

  Future<String?> _fetchSharePrice(String ticker) async {
    try {
      final cleanTicker = ticker.replaceAll(' ', '').trim();
      final uri = Uri.https(
        'query1.finance.yahoo.com',
        '/v8/finance/chart/$cleanTicker',
        {'range': '1d', 'interval': '1d'},
      );
      final resp = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) return null;
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final chart = decoded['chart'] as Map<String, dynamic>?;
      final results = chart?['result'] as List<dynamic>? ?? const [];
      if (results.isEmpty) return null;
      final meta =
          (results.first as Map<String, dynamic>)['meta'] as Map<String, dynamic>?;
      final price = (meta?['regularMarketPrice'] as num?)?.toDouble();
      final currency = (meta?['currency'] as String? ?? 'USD').trim();
      if (price == null) return null;
      return '$cleanTicker • \$${price.toStringAsFixed(2)} $currency';
    } catch (_) {
      return null;
    }
  }

  static String _simplifySummary(String extract) {
    final clean = extract
        .replaceAll(RegExp(r'\s*\([^)]*\)\s*'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (clean.isEmpty) return '';
    final sentences = clean.split(RegExp(r'(?<=[.!?])\s+'));
    final buffer = StringBuffer();
    for (final sentence in sentences.take(6)) {
      if (buffer.length + sentence.length > 1100) break;
      if (buffer.isNotEmpty) buffer.write(' ');
      buffer.write(sentence);
    }
    return buffer.isEmpty ? clean : buffer.toString();
  }

  static String? _firstEntityIdClaim(dynamic rawClaims) {
    if (rawClaims is! List || rawClaims.isEmpty) return null;
    final first = rawClaims.first as Map<String, dynamic>?;
    final datavalue =
        (first?['mainsnak'] as Map<String, dynamic>?)?['datavalue']
            as Map<String, dynamic>?;
    final value = datavalue?['value'] as Map<String, dynamic>?;
    return value?['id'] as String?;
  }

  static String? _extractYearClaim(dynamic rawClaims) {
    if (rawClaims is! List || rawClaims.isEmpty) return null;
    final first = rawClaims.first as Map<String, dynamic>?;
    final datavalue =
        (first?['mainsnak'] as Map<String, dynamic>?)?['datavalue']
            as Map<String, dynamic>?;
    final timeStr =
        (datavalue?['value'] as Map<String, dynamic>?)?['time'] as String?;
    if (timeStr == null) return null;
    final m = RegExp(r'[+-]?(\d{4})').firstMatch(timeStr);
    return m?.group(1);
  }

  static ({double amount, String? year})? _extractLatestQuantityClaim(
    dynamic rawClaims,
  ) {
    if (rawClaims is! List || rawClaims.isEmpty) return null;
    ({double amount, String? year})? best;
    for (final raw in rawClaims.whereType<Map<String, dynamic>>()) {
      final datavalue =
          (raw['mainsnak'] as Map<String, dynamic>?)?['datavalue']
              as Map<String, dynamic>?;
      final amtRaw =
          (datavalue?['value'] as Map<String, dynamic>?)?['amount'] as String?;
      final parsed = amtRaw != null ? double.tryParse(amtRaw) : null;
      if (parsed == null) continue;

      String? year;
      final qualifiers = raw['qualifiers'] as Map<String, dynamic>?;
      final p585 = qualifiers?['P585'] as List<dynamic>?;
      if (p585 != null && p585.isNotEmpty) {
        final dv =
            (p585.first as Map<String, dynamic>)['datavalue']
                as Map<String, dynamic>?;
        final t = (dv?['value'] as Map<String, dynamic>?)?['time'] as String?;
        if (t != null) {
          year = RegExp(r'[+-]?(\d{4})').firstMatch(t)?.group(1);
        }
      }

      if (best == null ||
          ((year ?? '').compareTo(best.year ?? '') >= 0)) {
        best = (amount: parsed, year: year);
      }
    }
    return best;
  }

  static String? _extractTickerClaim(dynamic rawClaims) {
    if (rawClaims is! List || rawClaims.isEmpty) return null;
    for (final raw in rawClaims.whereType<Map<String, dynamic>>()) {
      final qualifiers = raw['qualifiers'] as Map<String, dynamic>?;
      final p249 = qualifiers?['P249'] as List<dynamic>?;
      if (p249 != null && p249.isNotEmpty) {
        final dv =
            (p249.first as Map<String, dynamic>)['datavalue']
                as Map<String, dynamic>?;
        final val = dv?['value'] as String?;
        if (val != null && val.trim().isNotEmpty) {
          return val.trim();
        }
      }
    }
    return null;
  }

  static String _formatCompactCount(double value) {
    final rounded = value.round();
    if (rounded >= 1000000) {
      return '~${(rounded / 1000000).toStringAsFixed(1)}M';
    }
    if (rounded >= 1000) {
      return '~${(rounded / 1000).toStringAsFixed(rounded >= 10000 ? 0 : 1)}k';
    }
    return '$rounded';
  }

  static String _formatCurrencyCompact(double value, {String? year}) {
    final absVal = value.abs();
    final sign = value < 0 ? '-' : '';
    String formatted;
    if (absVal >= 1e12) {
      formatted = '$sign\$${(absVal / 1e12).toStringAsFixed(2)}T';
    } else if (absVal >= 1e9) {
      formatted = '$sign\$${(absVal / 1e9).toStringAsFixed(1)}B';
    } else if (absVal >= 1e6) {
      formatted = '$sign\$${(absVal / 1e6).toStringAsFixed(1)}M';
    } else {
      formatted = '$sign\$${absVal.round()}';
    }
    return year != null ? '$formatted ($year)' : formatted;
  }

  static String _capitalize(String s) {
    final t = s.trim();
    if (t.isEmpty) return t;
    return t[0].toUpperCase() + t.substring(1);
  }

  static String? _capitalizeOrNull(String? s) {
    if (s == null || s.trim().isEmpty) return null;
    return _capitalize(s);
  }
}
