# Files

The atomic write and the cross-process lock that `KeelFiles` implements: how a file is replaced so
that a process killed at any moment leaves the old bytes or the new ones, never a mix; how the
temporary files a killed write leaves are recognized and removed; and how processes take turns.
A consumer in another language that writes the same folders follows the same rules.

| File | What it is |
|---|---|
| `README.md` | This contract. |
| [`crash-points.json`](crash-points.json) | The points at which an atomic write may be killed, in the shape of [`../conventions/crash-points.schema.json`](../conventions/crash-points.schema.json) and its rules (`../conventions/README.md`, Crash points). |

## Targets

- **A target** is a root folder and a path below it: segments joined by `/`, none of them empty,
  `.` or `..`, and none holding a NUL byte. The root is the folder itself, never a symbolic link
  to one; the folders above it are the consumer's.
- **Containment by identity.** A write walks the target's folders from the root and records each
  one's device and inode. A symbolic link anywhere on the way, or at the target, is refused as
  leaving the root. Just before the replacement, every folder on the way is checked again and must
  still be the one the walk recorded; a root that is gone by then is unavailable, any other change
  leaves the root.
- **Reading** a target walks the same way and opens the file without following a link. A missing
  folder on the way, or nothing at the target, reads as absent.

## The atomic write

A write names what it expects at the target: **absent**, for a creation, or **holding** exactly
some bytes, for a replacement. The caller has validated the new bytes. The write then:

1. walks the folders, creating a missing one only for a creation and flushing the folder it was
   made in, and holds the target to the expectation;
2. creates a temporary file beside the target with a name no other file has (Temporary names),
   writes the new bytes, gives it the permission bits of the file it replaces, and flushes it to
   stable storage (on Darwin with `F_FULLFSYNC`, falling back to `fsync` on a volume that refuses
   it);
3. checks every folder on the way again and holds the target to the expectation again;
4. puts the file in place: a replacement renames the temporary file over the target; a creation
   links it to the target's name, which fails when anything has appeared there, then removes the
   temporary name. A volume without hard links gets the rename after the check of step 3;
5. checks that the file now at the target is the one it wrote, by device and inode, and flushes
   the folder.

A failure before step 4 removes the temporary file and leaves the target as it was; folders a
creation made stay. A failure in step 5 is reported although the new file may be at the target;
the caller reads the target to learn which. Once a creation's link succeeded, a temporary name
that cannot be removed is left for the sweep and the write still succeeds. A target the
expectation refuses is reported with what is there: its bytes when it is a regular file.

## Temporary names

A temporary file is named `.<name>.<random><suffix>`: a dot, the target's file name, a dot,
sixteen lowercase hexadecimal digits from the system's random source, and the consumer's suffix, a
dot followed by lowercase ASCII letters, digits and hyphens. The consumer picks a suffix its own
scans never read, so a temporary file is never taken for data.
A name is a leftover exactly when it has that shape with a non-empty file name; nothing else
matches, so a file a person made is never swept. A target whose own name has that shape is refused.

## Leftover sweep

At startup, before it reads its folders, a consumer sweeps each root: every regular file whose
name is a leftover, in the root and every folder below it, is removed. A symbolic link is never
followed or removed, and a root that is itself a link is left alone. The sweep reports what it
removed and what it could not remove; a file it cannot remove stays, and no scan reads it.

## The lock

An advisory lock on a lock file serializes writers across processes, with `flock` (exclusive).
Opening the lock file creates it when it is missing, never follows a symbolic link, and is closed
in any child process the holder starts, so a child never keeps the lock. A writer either waits
for the lock or asks once and is told it is held. The kernel releases the lock when the holder
releases it, closes the file or dies. The lock is advisory: a process that never asks for it, such
as an editor, is not stopped, which is why every write also checks its expectation.

## Crash points

`crash-points.json` lists where a write may be killed and what a restart finds. A test injects a
crash at each point by answering true when the write asks about it: the write stops there and
returns, as a process that died would, without removing anything it made. The test then runs the
sweep and checks `finds`, `settles` and `holds`. A consumer's own registry lists its own points;
an atomic write inside one of its operations needs no second entry.
