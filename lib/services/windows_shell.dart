import 'dart:convert';
import 'dart:io';

/// Runs a PowerShell script without quoting trouble (-EncodedCommand takes UTF-16LE base64).
class WindowsShell {
  static Future<ProcessResult> ps(String script) {
    final units = script.codeUnits;
    final bytes = <int>[
      for (final u in units) ...[u & 0xff, u >> 8],
    ];
    return Process.run('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-ExecutionPolicy',
      'Bypass',
      '-EncodedCommand',
      base64Encode(bytes),
    ]);
  }

  /// A PowerShell single-quoted string literal.
  static String q(String s) => "'${s.replaceAll("'", "''")}'";

  static Future<String> psText(String script) async {
    try {
      final r = await ps(script);
      return r.exitCode == 0 ? (r.stdout as String).trim() : '';
    } catch (_) {
      return '';
    }
  }

  /// Sends files and folders to the Recycle Bin; returns the ones that went.
  static Future<Set<String>> recycle(List<String> paths) async {
    if (paths.isEmpty) return {};
    final list = paths.map(q).join(',');
    final out = await psText('''
Add-Type -AssemblyName Microsoft.VisualBasic
foreach (\$p in @($list)) {
  try {
    if (Test-Path -LiteralPath \$p -PathType Container) {
      [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory(\$p, 'OnlyErrorDialogs', 'SendToRecycleBin')
    } elseif (Test-Path -LiteralPath \$p) {
      [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile(\$p, 'OnlyErrorDialogs', 'SendToRecycleBin')
    }
    if (-not (Test-Path -LiteralPath \$p)) { Write-Output \$p }
  } catch {}
}''');
    return {
      for (final l in const LineSplitter().convert(out))
        if (l.trim().isNotEmpty) l.trim(),
    };
  }

  /// Is any Gradle or Kotlin compile daemon running?
  static Future<bool> gradleDaemonRunning() async {
    final out = await psText(
      "Get-CimInstance Win32_Process -Filter \"Name='java.exe'\" | ForEach-Object { \$_.CommandLine }",
    );
    return out.contains('GradleDaemon') || out.contains('KotlinCompileDaemon');
  }
}
