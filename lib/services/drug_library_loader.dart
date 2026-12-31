import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;

import 'app_log.dart';
import 'database/valence_database.dart';

/// How an installed drug library was originally added by the user.
enum DrugLibrarySourceKind {
  repoUrl('repo_url'),
  zip('zip'),
  json('json'),
  legacySet('legacy_set');

  const DrugLibrarySourceKind(this.id);
  final String id;

  static DrugLibrarySourceKind fromId(String? raw) {
    for (final v in DrugLibrarySourceKind.values) {
      if (v.id == raw) return v;
    }
    return DrugLibrarySourceKind.zip;
  }
}

/// Metadata for a single dataset file declared in `valence_library.json`.
class DrugLibraryDatasetManifest {
  const DrugLibraryDatasetManifest({
    required this.id,
    required this.name,
    required this.path,
    this.nameI18n = const {},
    this.kind = 'custom',
    this.journalGroup,
    this.defaultEnabled = true,
  });

  final String id;
  final String name;
  final Map<String, String> nameI18n;
  final String path;
  final String kind;
  final String? journalGroup;
  final bool defaultEnabled;

  String displayNameForLocaleKey(String localeKey) {
    final direct = nameI18n[localeKey];
    if (direct != null && direct.trim().isNotEmpty) return direct.trim();
    final en = nameI18n['en'];
    if (en != null && en.trim().isNotEmpty) return en.trim();
    return name;
  }

  factory DrugLibraryDatasetManifest.fromJson(Map<String, dynamic> raw) {
    final id = raw['id']?.toString().trim() ?? '';
    final path = raw['path']?.toString().trim() ?? '';
    if (id.isEmpty) {
      throw const FormatException('Dataset entry missing non-empty "id"');
    }
    if (path.isEmpty) {
      throw FormatException('Dataset "$id" missing non-empty "path"');
    }
    final name = raw['name']?.toString().trim();
    final i18n = <String, String>{};
    if (raw['name_i18n'] is Map) {
      (raw['name_i18n'] as Map).forEach((k, v) {
        final key = k.toString().trim().toLowerCase();
        final val = v?.toString().trim() ?? '';
        if (key.isNotEmpty && val.isNotEmpty) {
          i18n[key] = val;
        }
      });
    }
    final jg = raw['journal_group']?.toString().trim();
    return DrugLibraryDatasetManifest(
      id: id,
      name: (name != null && name.isNotEmpty) ? name : id,
      nameI18n: Map.unmodifiable(i18n),
      path: path,
      kind: raw['kind']?.toString().trim().isNotEmpty == true
          ? raw['kind'].toString().trim()
          : 'custom',
      journalGroup: (jg != null && jg.isNotEmpty) ? jg : null,
      defaultEnabled: raw['default_enabled'] != false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    if (nameI18n.isNotEmpty) 'name_i18n': nameI18n,
    'path': path,
    'kind': kind,
    if (journalGroup != null) 'journal_group': journalGroup,
    'default_enabled': defaultEnabled,
  };
}

/// Root manifest parsed from `valence_library.json` (§30.9).
class DrugLibraryManifest {
  const DrugLibraryManifest({
    required this.schemaVersion,
    required this.id,
    required this.name,
    required this.version,
    this.description = '',
    this.author = '',
    this.homepage = '',
    this.license = '',
    required this.datasets,
    this.ddiPaths = const [],
    this.insertPaths = const [],
  });

  final int schemaVersion;
  final String id;
  final String name;
  final String version;
  final String description;
  final String author;
  final String homepage;
  final String license;
  final List<DrugLibraryDatasetManifest> datasets;
  final List<String> ddiPaths;
  final List<String> insertPaths;

  factory DrugLibraryManifest.fromJson(Map<String, dynamic> raw) {
    final vRaw = raw['schema_version'];
    final schemaVersion = vRaw is int
        ? vRaw
        : (vRaw is num && vRaw == vRaw.roundToDouble())
        ? vRaw.round()
        : 1;
    if (schemaVersion < 1 ||
        schemaVersion > DrugLibraryLoader.maxSupportedSchemaVersion) {
      throw FormatException(
        'Unsupported valence_library.json schema_version: $schemaVersion '
        '(max supported: ${DrugLibraryLoader.maxSupportedSchemaVersion})',
      );
    }
    final id = raw['id']?.toString().trim() ?? '';
    final name = raw['name']?.toString().trim() ?? '';
    if (id.isEmpty) {
      throw const FormatException('Manifest missing non-empty "id"');
    }
    if (name.isEmpty) {
      throw const FormatException('Manifest missing non-empty "name"');
    }
    final rawDatasets = raw['datasets'];
    if (rawDatasets is! List || rawDatasets.isEmpty) {
      throw const FormatException(
        'Manifest must declare a non-empty "datasets" array',
      );
    }
    final datasets = <DrugLibraryDatasetManifest>[];
    final seenIds = <String>{};
    for (final item in rawDatasets) {
      if (item is! Map) continue;
      final ds = DrugLibraryDatasetManifest.fromJson(
        Map<String, dynamic>.from(item),
      );
      if (seenIds.add(ds.id)) {
        datasets.add(ds);
      }
    }
    if (datasets.isEmpty) {
      throw const FormatException('Manifest contains no valid dataset entries');
    }
    List<String> stringList(dynamic v) {
      if (v is! List) return const [];
      return [
        for (final item in v)
          if (item != null && item.toString().trim().isNotEmpty)
            item.toString().trim(),
      ];
    }

    return DrugLibraryManifest(
      schemaVersion: schemaVersion,
      id: id,
      name: name,
      version: raw['version']?.toString().trim().isNotEmpty == true
          ? raw['version'].toString().trim()
          : '1.0.0',
      description: raw['description']?.toString().trim() ?? '',
      author: raw['author']?.toString().trim() ?? '',
      homepage: raw['homepage']?.toString().trim() ?? '',
      license: raw['license']?.toString().trim() ?? '',
      datasets: List.unmodifiable(datasets),
      ddiPaths: List.unmodifiable(stringList(raw['ddi'])),
      insertPaths: List.unmodifiable(stringList(raw['inserts'])),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schema_version': schemaVersion,
    'id': id,
    'name': name,
    'version': version,
    if (description.isNotEmpty) 'description': description,
    if (author.isNotEmpty) 'author': author,
    if (homepage.isNotEmpty) 'homepage': homepage,
    if (license.isNotEmpty) 'license': license,
    'datasets': [for (final d in datasets) d.toJson()],
    if (ddiPaths.isNotEmpty) 'ddi': ddiPaths,
    if (insertPaths.isNotEmpty) 'inserts': insertPaths,
  };
}

/// Loaded raw drug records belonging to a single dataset inside a library.
class LoadedDrugLibraryDataset {
  const LoadedDrugLibraryDataset({
    required this.manifest,
    required this.rawDrugs,
  });

  final DrugLibraryDatasetManifest manifest;
  final List<Map<String, dynamic>> rawDrugs;

  int get drugCount => rawDrugs.length;
}

/// Lightweight external drug library reference stored inside backup envelopes
/// (`drugLibraries` external slice, §20.10) so missing libraries can be restored
/// after migrating to a fresh empty-catalog install.
class BackupDrugLibraryRef {
  const BackupDrugLibraryRef({
    required this.id,
    required this.name,
    this.version = '1.0.0',
    this.sourceKind = DrugLibrarySourceKind.zip,
    this.sourceUrl,
    this.enabled = true,
    this.enabledDatasetIds = const {},
  });

  final String id;
  final String name;
  final String version;
  final DrugLibrarySourceKind sourceKind;
  final String? sourceUrl;
  final bool enabled;
  final Set<String> enabledDatasetIds;

  bool get canRestoreFromUrl =>
      sourceUrl != null && sourceUrl!.trim().isNotEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'version': version,
    'sourceKind': sourceKind.id,
    if (sourceUrl != null && sourceUrl!.trim().isNotEmpty)
      'sourceUrl': sourceUrl!.trim(),
    'enabled': enabled,
    'enabledDatasetIds': enabledDatasetIds.toList()..sort(),
  };

  static BackupDrugLibraryRef? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    final id = m['id']?.toString().trim() ?? '';
    final name = m['name']?.toString().trim() ?? '';
    if (id.isEmpty || name.isEmpty) return null;
    final rawUrl = m['sourceUrl']?.toString().trim();
    final enabledIds = <String>{};
    if (m['enabledDatasetIds'] is List) {
      for (final item in m['enabledDatasetIds'] as List) {
        final s = item?.toString().trim() ?? '';
        if (s.isNotEmpty) enabledIds.add(s);
      }
    }
    return BackupDrugLibraryRef(
      id: id,
      name: name,
      version: m['version']?.toString().trim().isNotEmpty == true
          ? m['version'].toString().trim()
          : '1.0.0',
      sourceKind: DrugLibrarySourceKind.fromId(m['sourceKind']?.toString()),
      sourceUrl: (rawUrl != null && rawUrl.isNotEmpty) ? rawUrl : null,
      enabled: m['enabled'] != false,
      enabledDatasetIds: Set.unmodifiable(enabledIds),
    );
  }
}

/// Fully hydrated drug library stored in the encrypted Drift database.
class InstalledDrugLibrary {
  const InstalledDrugLibrary({
    required this.manifest,
    required this.sourceKind,
    this.sourceUrl,
    this.enabled = true,
    required this.enabledDatasetIds,
    required this.datasets,
    this.ddiPayloads = const [],
    this.inserts = const {},
    required this.installedAtMs,
    required this.updatedAtMs,
  });

  final DrugLibraryManifest manifest;
  final DrugLibrarySourceKind sourceKind;
  final String? sourceUrl;
  final bool enabled;
  final Set<String> enabledDatasetIds;
  final List<LoadedDrugLibraryDataset> datasets;
  final List<Map<String, dynamic>> ddiPayloads;
  final Map<String, Map<String, dynamic>> inserts;
  final int installedAtMs;
  final int updatedAtMs;

  String get id => manifest.id;
  String get name => manifest.name;
  String get version => manifest.version;
  String get description => manifest.description;

  bool get canUpdateFromUrl =>
      sourceUrl != null && sourceUrl!.trim().isNotEmpty;

  bool get hasMultipleDatasets => datasets.length > 1;

  bool isDatasetEnabled(String datasetId) =>
      enabledDatasetIds.contains(datasetId);

  int get totalDrugCount {
    var count = 0;
    for (final ds in datasets) {
      count += ds.drugCount;
    }
    return count;
  }

  int get activeDrugCount {
    if (!enabled) return 0;
    var count = 0;
    for (final ds in datasets) {
      if (enabledDatasetIds.contains(ds.manifest.id)) {
        count += ds.drugCount;
      }
    }
    return count;
  }

  BackupDrugLibraryRef toBackupRef() => BackupDrugLibraryRef(
    id: id,
    name: name,
    version: version,
    sourceKind: sourceKind,
    sourceUrl: sourceUrl,
    enabled: enabled,
    enabledDatasetIds: enabledDatasetIds,
  );

  InstalledDrugLibrary copyWith({
    DrugLibraryManifest? manifest,
    DrugLibrarySourceKind? sourceKind,
    String? sourceUrl,
    bool? enabled,
    Set<String>? enabledDatasetIds,
    List<LoadedDrugLibraryDataset>? datasets,
    List<Map<String, dynamic>>? ddiPayloads,
    Map<String, Map<String, dynamic>>? inserts,
    int? installedAtMs,
    int? updatedAtMs,
  }) => InstalledDrugLibrary(
    manifest: manifest ?? this.manifest,
    sourceKind: sourceKind ?? this.sourceKind,
    sourceUrl: sourceUrl ?? this.sourceUrl,
    enabled: enabled ?? this.enabled,
    enabledDatasetIds: enabledDatasetIds ?? this.enabledDatasetIds,
    datasets: datasets ?? this.datasets,
    ddiPayloads: ddiPayloads ?? this.ddiPayloads,
    inserts: inserts ?? this.inserts,
    installedAtMs: installedAtMs ?? this.installedAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );

  String encodePayloadJson() => jsonEncode(<String, dynamic>{
    'datasets': {for (final ds in datasets) ds.manifest.id: ds.rawDrugs},
    if (ddiPayloads.isNotEmpty) 'ddi': ddiPayloads,
    if (inserts.isNotEmpty) 'inserts': inserts,
  });

  static InstalledDrugLibrary? fromDbRow(DbDrugLibraryRow row) {
    try {
      final manifestMap = Map<String, dynamic>.from(
        jsonDecode(row.manifestJson) as Map,
      );
      final manifest = DrugLibraryManifest.fromJson(manifestMap);
      final payload = Map<String, dynamic>.from(
        jsonDecode(row.payloadJson) as Map,
      );
      final rawDatasetsMap = payload['datasets'] is Map
          ? Map<String, dynamic>.from(payload['datasets'] as Map)
          : const <String, dynamic>{};

      final datasets = <LoadedDrugLibraryDataset>[];
      for (final dsManifest in manifest.datasets) {
        final rawList = rawDatasetsMap[dsManifest.id];
        final items = rawList is List
            ? [
                for (final item in rawList)
                  if (item is Map) Map<String, dynamic>.from(item),
              ]
            : <Map<String, dynamic>>[];
        datasets.add(
          LoadedDrugLibraryDataset(
            manifest: dsManifest,
            rawDrugs: List.unmodifiable(items),
          ),
        );
      }

      final ddiPayloads = <Map<String, dynamic>>[];
      if (payload['ddi'] is List) {
        for (final item in payload['ddi'] as List) {
          if (item is Map) {
            ddiPayloads.add(Map<String, dynamic>.from(item));
          }
        }
      }

      final inserts = <String, Map<String, dynamic>>{};
      if (payload['inserts'] is Map) {
        (payload['inserts'] as Map).forEach((k, v) {
          if (v is Map) {
            inserts[k.toString()] = Map<String, dynamic>.from(v);
          }
        });
      }

      final enabledSet = <String>{};
      final enabledDecoded = jsonDecode(row.enabledDatasetIdsJson);
      if (enabledDecoded is List) {
        for (final item in enabledDecoded) {
          final id = item?.toString().trim() ?? '';
          if (id.isNotEmpty) enabledSet.add(id);
        }
      }

      return InstalledDrugLibrary(
        manifest: manifest,
        sourceKind: DrugLibrarySourceKind.fromId(row.sourceKind),
        sourceUrl: row.sourceUrl,
        enabled: row.enabled,
        enabledDatasetIds: Set.unmodifiable(enabledSet),
        datasets: List.unmodifiable(datasets),
        ddiPayloads: List.unmodifiable(ddiPayloads),
        inserts: Map.unmodifiable(inserts),
        installedAtMs: row.installedAtMs,
        updatedAtMs: row.updatedAtMs,
      );
    } on Object catch (e) {
      appLog('InstalledDrugLibrary.fromDbRow(${row.id}) failed: $e');
      return null;
    }
  }
}

enum ResolvedSourceMode { githubRepo, directManifestJson, directZip }

/// Normalized URL target resolved from user input.
class ResolvedLibrarySource {
  const ResolvedLibrarySource({
    required this.mode,
    required this.displayUrl,
    this.githubOwner,
    this.githubRepo,
    this.githubRef,
    this.directUrl,
  });

  final ResolvedSourceMode mode;
  final String displayUrl;
  final String? githubOwner;
  final String? githubRepo;
  final String? githubRef;
  final Uri? directUrl;
}

/// Loader and parser for standardized Valence Drug Libraries (§30.9).
///
/// Supports:
/// - GitHub repository URLs (`https://github.com/owner/repo`, `.../tree/<ref>`,
///   or shorthand `owner/repo[@ref]`), fetched via `raw.githubusercontent.com`
///   for native + Flutter Web CORS compatibility;
/// - Direct `valence_library.json` or drug-array `.json` URLs;
/// - Direct `.zip` archive URLs;
/// - Local `.zip` archives (including GitHub "Download ZIP" single-root wrapper
///   folders and manifest-less fallback);
/// - Local bare `.json` drug array files.
class DrugLibraryLoader {
  const DrugLibraryLoader._();

  static const int maxSupportedSchemaVersion = 1;
  static const String manifestFileName = 'valence_library.json';

  static String _slugify(String raw) {
    final s = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return s.isEmpty ? 'custom-library' : s;
  }

  static String _stripBom(String text) =>
      text.startsWith('\uFEFF') ? text.substring(1) : text;

  static String _normalizeRelativePath(String rawPath) {
    var p = rawPath.replaceAll('\\', '/').trim();
    while (p.startsWith('./')) {
      p = p.substring(2);
    }
    while (p.startsWith('/')) {
      p = p.substring(1);
    }
    if (p.isEmpty ||
        p.split('/').contains('..') ||
        p.contains('://') ||
        p.startsWith('//')) {
      throw FormatException('Unsafe or invalid library asset path: "$rawPath"');
    }
    return p;
  }

  static bool _isZipBytes(String filename, Uint8List bytes) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        (bytes[2] == 0x03 || bytes[2] == 0x05 || bytes[2] == 0x07)) {
      return true;
    }
    return filename.toLowerCase().endsWith('.zip');
  }

  /// Parses user-entered repository URL, GitHub shorthand, direct manifest
  /// JSON URL, or direct ZIP URL into a [ResolvedLibrarySource].
  static ResolvedLibrarySource resolveUrl(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Repository or file URL cannot be empty');
    }

    // Shorthand: owner/repo or owner/repo@ref
    final shorthandMatch = RegExp(
      r'^([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+?)(?:\.git)?(?:@([A-Za-z0-9_./-]+))?$',
    ).firstMatch(trimmed);
    if (shorthandMatch != null) {
      final owner = shorthandMatch.group(1)!;
      final repo = shorthandMatch.group(2)!;
      final ref = shorthandMatch.group(3);
      final canonical = ref == null
          ? 'https://github.com/$owner/$repo'
          : 'https://github.com/$owner/$repo/tree/$ref';
      return ResolvedLibrarySource(
        mode: ResolvedSourceMode.githubRepo,
        displayUrl: canonical,
        githubOwner: owner,
        githubRepo: repo,
        githubRef: ref,
      );
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw FormatException('Invalid URL: "$trimmed"');
    }

    final host = uri.host.toLowerCase();
    final pathLower = uri.path.toLowerCase();

    // Direct ZIP archive URL (including GitHub archive/zipball links)
    if (pathLower.endsWith('.zip') ||
        (host == 'github.com' &&
            (pathLower.contains('/archive/') || pathLower.contains('/zipball/'))) ||
        (host == 'api.github.com' && pathLower.contains('/zipball'))) {
      return ResolvedLibrarySource(
        mode: ResolvedSourceMode.directZip,
        displayUrl: uri.toString(),
        directUrl: uri,
      );
    }

    // Direct JSON URL (valence_library.json or bare drug array .json)
    if (pathLower.endsWith('.json')) {
      return ResolvedLibrarySource(
        mode: ResolvedSourceMode.directManifestJson,
        displayUrl: uri.toString(),
        directUrl: uri,
      );
    }

    // GitHub repository URL: https://github.com/owner/repo[/tree/<ref>]
    if (host == 'github.com' || host == 'www.github.com') {
      final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (segments.length >= 2) {
        final owner = segments[0];
        var repo = segments[1];
        if (repo.endsWith('.git')) {
          repo = repo.substring(0, repo.length - 4);
        }
        String? ref;
        if (segments.length >= 4 &&
            (segments[2] == 'tree' || segments[2] == 'blob')) {
          ref = segments.sublist(3).join('/');
          if (segments[2] == 'blob' && ref.endsWith('/$manifestFileName')) {
            ref = ref.substring(0, ref.length - manifestFileName.length - 1);
          }
        }
        final canonical = ref == null
            ? 'https://github.com/$owner/$repo'
            : 'https://github.com/$owner/$repo/tree/$ref';
        return ResolvedLibrarySource(
          mode: ResolvedSourceMode.githubRepo,
          displayUrl: canonical,
          githubOwner: owner,
          githubRepo: repo,
          githubRef: ref,
        );
      }
    }

    // Generic directory URL: assume <url>/valence_library.json
    final normalizedPath = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
    final manifestUri = uri.replace(path: '$normalizedPath$manifestFileName');
    return ResolvedLibrarySource(
      mode: ResolvedSourceMode.directManifestJson,
      displayUrl: uri.toString(),
      directUrl: manifestUri,
    );
  }

  /// Fetches and builds an [InstalledDrugLibrary] from a remote repository URL,
  /// direct manifest URL, or direct `.zip` URL.
  static Future<InstalledDrugLibrary> loadFromUrl(
    String rawUrl, {
    http.Client? client,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final resolved = resolveUrl(rawUrl);
    final ownClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      switch (resolved.mode) {
        case ResolvedSourceMode.directZip:
          final resp = await httpClient.get(resolved.directUrl!).timeout(timeout);
          if (resp.statusCode != 200) {
            throw FormatException(
              'Failed to download ZIP (HTTP ${resp.statusCode})',
            );
          }
          final filename = resolved.directUrl!.pathSegments.isNotEmpty
              ? resolved.directUrl!.pathSegments.last
              : 'library.zip';
          return parseFromBytes(
            filename,
            resp.bodyBytes,
            sourceKind: DrugLibrarySourceKind.repoUrl,
            sourceUrl: resolved.displayUrl,
          );

        case ResolvedSourceMode.githubRepo:
          final refsToTry = resolved.githubRef != null
              ? <String>[resolved.githubRef!]
              : const <String>['main', 'master'];
          Uri? baseRawUri;
          String? manifestText;
          int? lastStatus;
          for (final ref in refsToTry) {
            final base = Uri.parse(
              'https://raw.githubusercontent.com/'
              '${resolved.githubOwner}/${resolved.githubRepo}/$ref/',
            );
            final manifestUri = base.resolve(manifestFileName);
            final resp = await httpClient.get(manifestUri).timeout(timeout);
            lastStatus = resp.statusCode;
            if (resp.statusCode == 200) {
              baseRawUri = base;
              manifestText = _stripBom(utf8.decode(resp.bodyBytes));
              break;
            }
          }
          if (baseRawUri == null || manifestText == null) {
            throw FormatException(
              'Could not fetch $manifestFileName from ${resolved.displayUrl} '
              '(HTTP ${lastStatus ?? 'error'})',
            );
          }
          return await _loadFromManifestHttp(
            manifestText: manifestText,
            baseUri: baseRawUri,
            sourceUrl: resolved.displayUrl,
            client: httpClient,
            timeout: timeout,
          );

        case ResolvedSourceMode.directManifestJson:
          final url = resolved.directUrl!;
          final resp = await httpClient.get(url).timeout(timeout);
          if (resp.statusCode != 200) {
            throw FormatException(
              'Failed to fetch $url (HTTP ${resp.statusCode})',
            );
          }
          final text = _stripBom(utf8.decode(resp.bodyBytes));
          final decoded = jsonDecode(text);
          if (decoded is Map && decoded['datasets'] is List) {
            final baseUri = url.resolve('./');
            return await _loadFromManifestHttp(
              manifestText: text,
              baseUri: baseUri,
              sourceUrl: resolved.displayUrl,
              client: httpClient,
              timeout: timeout,
            );
          }
          // Bare drug array JSON hosted over HTTP
          final filename = url.pathSegments.isNotEmpty
              ? url.pathSegments.last
              : 'remote_drugs.json';
          return parseBareJsonString(
            filename: filename,
            content: text,
            sourceKind: DrugLibrarySourceKind.repoUrl,
            sourceUrl: resolved.displayUrl,
          );
      }
    } finally {
      if (ownClient) {
        httpClient.close();
      }
    }
  }

  static Future<InstalledDrugLibrary> _loadFromManifestHttp({
    required String manifestText,
    required Uri baseUri,
    required String sourceUrl,
    required http.Client client,
    required Duration timeout,
  }) async {
    final decoded = jsonDecode(manifestText);
    if (decoded is! Map) {
      throw const FormatException('valence_library.json root must be a JSON object');
    }
    final manifest = DrugLibraryManifest.fromJson(
      Map<String, dynamic>.from(decoded),
    );

    Future<String> fetchRelative(String relPath) async {
      final safe = _normalizeRelativePath(relPath);
      final target = baseUri.resolve(safe);
      final resp = await client.get(target).timeout(timeout);
      if (resp.statusCode != 200) {
        throw FormatException(
          'Failed to fetch "$safe" (HTTP ${resp.statusCode})',
        );
      }
      return _stripBom(utf8.decode(resp.bodyBytes));
    }

    final datasetTexts = await Future.wait([
      for (final ds in manifest.datasets) fetchRelative(ds.path),
    ]);
    final ddiTexts = await Future.wait([
      for (final path in manifest.ddiPaths) fetchRelative(path),
    ]);
    final insertTexts = await Future.wait([
      for (final path in manifest.insertPaths) fetchRelative(path),
    ]);

    return _assembleLibrary(
      manifest: manifest,
      datasetTexts: datasetTexts,
      ddiTexts: ddiTexts,
      insertTexts: insertTexts,
      sourceKind: DrugLibrarySourceKind.repoUrl,
      sourceUrl: sourceUrl,
    );
  }

  /// Parses an [InstalledDrugLibrary] from local file bytes (`.zip` or `.json`).
  static InstalledDrugLibrary parseFromBytes(
    String filename,
    Uint8List bytes, {
    DrugLibrarySourceKind? sourceKind,
    String? sourceUrl,
  }) {
    if (_isZipBytes(filename, bytes)) {
      return _parseZipArchive(
        filename: filename,
        bytes: bytes,
        sourceKind: sourceKind ?? DrugLibrarySourceKind.zip,
        sourceUrl: sourceUrl,
      );
    }
    final text = _stripBom(utf8.decode(bytes, allowMalformed: true));
    return parseBareJsonString(
      filename: filename,
      content: text,
      sourceKind: sourceKind ?? DrugLibrarySourceKind.json,
      sourceUrl: sourceUrl,
    );
  }

  static InstalledDrugLibrary _parseZipArchive({
    required String filename,
    required Uint8List bytes,
    required DrugLibrarySourceKind sourceKind,
    String? sourceUrl,
  }) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final rawFiles = <String, ArchiveFile>{};
    for (final file in archive) {
      if (!file.isFile) continue;
      final normalized = file.name.replaceAll('\\', '/').trim();
      if (normalized.isEmpty ||
          normalized.startsWith('__MACOSX/') ||
          normalized.split('/').any((seg) => seg.startsWith('._'))) {
        continue;
      }
      final cleaned = normalized.startsWith('./')
          ? normalized.substring(2)
          : normalized;
      if (cleaned.isNotEmpty) {
        rawFiles[cleaned] = file;
      }
    }

    if (rawFiles.isEmpty) {
      throw const FormatException('ZIP archive is empty');
    }

    // Unwrap a single top-level directory (standard GitHub "Download ZIP" layout)
    var files = rawFiles;
    if (!rawFiles.containsKey(manifestFileName)) {
      final firstSegments = <String>{};
      var allNested = true;
      for (final path in rawFiles.keys) {
        final slash = path.indexOf('/');
        if (slash <= 0) {
          allNested = false;
          break;
        }
        firstSegments.add(path.substring(0, slash));
      }
      if (allNested && firstSegments.length == 1) {
        final prefix = '${firstSegments.first}/';
        files = {
          for (final e in rawFiles.entries)
            e.key.substring(prefix.length): e.value,
        };
      }
    }

    String readUtf8(ArchiveFile f) =>
        _stripBom(utf8.decode(f.content, allowMalformed: true));

    final manifestEntry = files[manifestFileName];
    if (manifestEntry != null) {
      final decoded = jsonDecode(readUtf8(manifestEntry));
      if (decoded is! Map) {
        throw const FormatException(
          'valence_library.json root must be a JSON object',
        );
      }
      final manifest = DrugLibraryManifest.fromJson(
        Map<String, dynamic>.from(decoded),
      );
      final datasetTexts = <String>[];
      for (final ds in manifest.datasets) {
        final rel = _normalizeRelativePath(ds.path);
        final entry = files[rel];
        if (entry == null) {
          throw FormatException('Dataset "$rel" not found in ZIP archive');
        }
        datasetTexts.add(readUtf8(entry));
      }
      final ddiTexts = <String>[];
      for (final p in manifest.ddiPaths) {
        final rel = _normalizeRelativePath(p);
        final entry = files[rel];
        if (entry != null) {
          ddiTexts.add(readUtf8(entry));
        }
      }
      final insertTexts = <String>[];
      for (final p in manifest.insertPaths) {
        final rel = _normalizeRelativePath(p);
        final entry = files[rel];
        if (entry != null) {
          insertTexts.add(readUtf8(entry));
        }
      }
      return _assembleLibrary(
        manifest: manifest,
        datasetTexts: datasetTexts,
        ddiTexts: ddiTexts,
        insertTexts: insertTexts,
        sourceKind: sourceKind,
        sourceUrl: sourceUrl,
      );
    }

    // Fallback: ZIP without valence_library.json — scan .json files automatically
    final baseName = filename.replaceFirst(
      RegExp(r'\.zip$', caseSensitive: false),
      '',
    );
    final syntheticDatasets = <DrugLibraryDatasetManifest>[];
    final datasetTexts = <String>[];
    final ddiTexts = <String>[];
    final insertTexts = <String>[];

    final jsonPaths = files.keys
        .where((p) => p.toLowerCase().endsWith('.json'))
        .toList()
      ..sort();

    for (final path in jsonPaths) {
      final text = readUtf8(files[path]!);
      try {
        final decoded = jsonDecode(text);
        if (decoded is List && _looksLikeDrugList(decoded)) {
          final leaf = path.split('/').last.replaceFirst(
            RegExp(r'\.json$', caseSensitive: false),
            '',
          );
          syntheticDatasets.add(
            DrugLibraryDatasetManifest(
              id: _slugify(leaf),
              name: leaf,
              path: path,
              kind: 'custom',
              defaultEnabled: true,
            ),
          );
          datasetTexts.add(text);
        } else if (decoded is Map) {
          final m = Map<String, dynamic>.from(decoded);
          if (m['drugs'] is List && _looksLikeDrugList(m['drugs'] as List)) {
            final leaf = path.split('/').last.replaceFirst(
              RegExp(r'\.json$', caseSensitive: false),
              '',
            );
            syntheticDatasets.add(
              DrugLibraryDatasetManifest(
                id: _slugify(leaf),
                name: leaf,
                path: path,
                kind: 'custom',
                defaultEnabled: true,
              ),
            );
            datasetTexts.add(text);
          } else if (m['classes'] is List && m['interactions'] is List) {
            ddiTexts.add(text);
          } else if (_looksLikeInsertMap(m)) {
            insertTexts.add(text);
          }
        }
      } on Object catch (e) {
        appLog('DrugLibraryLoader: skipped non-library JSON "$path" ($e)');
      }
    }

    if (syntheticDatasets.isEmpty) {
      throw const FormatException(
        'ZIP archive contains neither valence_library.json nor valid drug JSON files',
      );
    }

    final manifest = DrugLibraryManifest(
      schemaVersion: 1,
      id: 'zip-${_slugify(baseName)}',
      name: baseName.trim().isEmpty ? 'Imported ZIP Library' : baseName.trim(),
      version: '1.0.0',
      datasets: List.unmodifiable(syntheticDatasets),
    );
    return _assembleLibrary(
      manifest: manifest,
      datasetTexts: datasetTexts,
      ddiTexts: ddiTexts,
      insertTexts: insertTexts,
      sourceKind: sourceKind,
      sourceUrl: sourceUrl,
    );
  }

  /// Parses a bare `.json` drug array or `{ "drugs": [...] }` file as a
  /// single-dataset [InstalledDrugLibrary].
  static InstalledDrugLibrary parseBareJsonString({
    required String filename,
    required String content,
    DrugLibrarySourceKind sourceKind = DrugLibrarySourceKind.json,
    String? sourceUrl,
  }) {
    final cleaned = _stripBom(content).trim();
    final decoded = jsonDecode(cleaned);
    final rawList = decoded is Map && decoded['drugs'] is List
        ? decoded['drugs'] as List
        : decoded is List
        ? decoded
        : null;
    if (rawList == null) {
      throw const FormatException(
        'Expected a JSON array of drugs or { "drugs": [...] }',
      );
    }
    final drugs = _extractDrugMaps(rawList);
    if (drugs.isEmpty) {
      throw const FormatException('No valid drugs found in JSON file');
    }
    final cleanName = filename
        .replaceFirst(RegExp(r'\.json$', caseSensitive: false), '')
        .trim();
    final displayName = cleanName.isEmpty ? 'Custom Library' : cleanName;
    final slug = _slugify(displayName);
    final dsManifest = DrugLibraryDatasetManifest(
      id: 'default',
      name: displayName,
      path: filename,
      kind: 'custom',
      defaultEnabled: true,
    );
    final manifest = DrugLibraryManifest(
      schemaVersion: 1,
      id: 'json-$slug',
      name: displayName,
      version: '1.0.0',
      datasets: [dsManifest],
    );
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return InstalledDrugLibrary(
      manifest: manifest,
      sourceKind: sourceKind,
      sourceUrl: sourceUrl,
      enabled: true,
      enabledDatasetIds: const {'default'},
      datasets: [
        LoadedDrugLibraryDataset(
          manifest: dsManifest,
          rawDrugs: List.unmodifiable(drugs),
        ),
      ],
      installedAtMs: nowMs,
      updatedAtMs: nowMs,
    );
  }

  static InstalledDrugLibrary _assembleLibrary({
    required DrugLibraryManifest manifest,
    required List<String> datasetTexts,
    required List<String> ddiTexts,
    required List<String> insertTexts,
    required DrugLibrarySourceKind sourceKind,
    String? sourceUrl,
  }) {
    final loadedDatasets = <LoadedDrugLibraryDataset>[];
    var totalDrugs = 0;

    for (var i = 0; i < manifest.datasets.length; i++) {
      final dsManifest = manifest.datasets[i];
      final decoded = jsonDecode(datasetTexts[i]);
      final rawList = decoded is Map && decoded['drugs'] is List
          ? decoded['drugs'] as List
          : decoded is List
          ? decoded
          : null;
      if (rawList == null) {
        throw FormatException(
          'Dataset "${dsManifest.id}" must be a JSON array of drugs',
        );
      }
      final drugs = _extractDrugMaps(rawList);
      totalDrugs += drugs.length;
      loadedDatasets.add(
        LoadedDrugLibraryDataset(
          manifest: dsManifest,
          rawDrugs: List.unmodifiable(drugs),
        ),
      );
    }

    if (totalDrugs == 0) {
      throw const FormatException('Drug library contains zero valid drugs');
    }

    final ddiPayloads = <Map<String, dynamic>>[];
    for (final text in ddiTexts) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map) {
          ddiPayloads.add(Map<String, dynamic>.from(decoded));
        }
      } on Object catch (e) {
        appLog('DrugLibraryLoader: skipped invalid DDI JSON ($e)');
      }
    }

    final inserts = <String, Map<String, dynamic>>{};
    for (final text in insertTexts) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (v is Map) {
              inserts[k.toString()] = Map<String, dynamic>.from(v);
            }
          });
        }
      } on Object catch (e) {
        appLog('DrugLibraryLoader: skipped invalid insert JSON ($e)');
      }
    }

    final defaultEnabledIds = {
      for (final ds in manifest.datasets)
        if (ds.defaultEnabled) ds.id,
    };
    if (defaultEnabledIds.isEmpty && manifest.datasets.isNotEmpty) {
      defaultEnabledIds.add(manifest.datasets.first.id);
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return InstalledDrugLibrary(
      manifest: manifest,
      sourceKind: sourceKind,
      sourceUrl: sourceUrl,
      enabled: true,
      enabledDatasetIds: Set.unmodifiable(defaultEnabledIds),
      datasets: List.unmodifiable(loadedDatasets),
      ddiPayloads: List.unmodifiable(ddiPayloads),
      inserts: Map.unmodifiable(inserts),
      installedAtMs: nowMs,
      updatedAtMs: nowMs,
    );
  }

  static List<Map<String, dynamic>> _extractDrugMaps(List<dynamic> rawList) {
    final out = <Map<String, dynamic>>[];
    for (final item in rawList) {
      if (item is! Map) continue;
      final m = Map<String, dynamic>.from(item);
      final id = m['drug_id']?.toString().trim() ?? '';
      final name = m['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) {
        out.add(m);
      }
    }
    return out;
  }

  static bool _looksLikeDrugList(List<dynamic> list) {
    for (final item in list) {
      if (item is Map && item['drug_id'] != null && item['name'] != null) {
        return true;
      }
    }
    return false;
  }

  static bool _looksLikeInsertMap(Map<String, dynamic> map) {
    if (map.isEmpty) return false;
    for (final v in map.values.take(3)) {
      if (v is Map && v['source'] != null) {
        return true;
      }
    }
    return false;
  }
}
