/// [name] when nothing has it yet, else the first of `stem (2).ext`,
/// `stem (3).ext`, … that [taken] doesn't know. Only the last extension
/// counts: `a.tar.gz` becomes `a.tar (2).gz`.
String freeName(String name, bool Function(String candidate) taken) {
  if (!taken(name)) return name;
  final dot = name.lastIndexOf('.');
  final stem = dot > 0 ? name.substring(0, dot) : name;
  final extension = dot > 0 ? name.substring(dot) : '';
  for (var n = 2; ; n++) {
    final candidate = '$stem ($n)$extension';
    if (!taken(candidate)) return candidate;
  }
}
