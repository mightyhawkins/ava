import AvaCore
import Foundation

// Background indexing daemon. Owns FSEvents and is the only writer to the
// index (INV-6). Implemented in Phase 5 (User Story 3).

FileHandle.standardError.write(Data("ava-indexd \(AvaCore.version) — not implemented yet\n".utf8))
exit(2)
