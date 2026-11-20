/// Values the phone app and the Mac receiver must agree on.
library;

/// TCP port the receiver listens on.
const int kPort = 8765;

/// Bonjour service type the receiver registers and the app browses for.
const String kServiceType = '_screensync._tcp';

/// Bonjour instance name the receiver registers.
const String kServiceName = 'screensync';

/// First path segment of an upload: `PUT /upload/<filename>`.
const String kUploadSegment = 'upload';

/// Request header with the file's modified time, in ms since epoch.
const String kTakenAtHeader = 'x-taken-at';

/// Body of the receiver's 200 reply, sent only once the file is on disk.
const String kSavedBody = 'saved';
