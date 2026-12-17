<!-- file-over-app: begin -->
**File over app.** The person's files are complete without the app: everything the person or
their agents define lives in plain files, in a format with a published specification, that any
editor can read and change. The app is a view and a helper over them.

1. **The files hold every definition and every value the person sets.** State outside them holds
   only caches of the files, the machine's own bookkeeping, trust decisions about the files,
   secret values and history.
2. **Every piece of state outside the files has a class,** a reason, a statement of whether
   altering it is detected, and the decision record that chose them. The class says what losing
   it costs:
   - *rebuildable*: rebuilt from the files with the same result; losing it costs time;
   - *disposable*: losing it costs history, speed or a question the person answers again, never
     a fact the files hold;
   - *authoritative*: losing it is repaired neither from the files nor by asking once; the product
     fails closed or shows the loss, never a grant or a success. Allowed only for a trust decision
     that any process able to write the files could otherwise forge, a secret value, or a record
     of something that happened which the files cannot reconstruct.
   Losing any piece never loosens anything. A piece whose alteration is not detected says so and
   names the threat-model section that accepts it. The product says which classes it allows;
   allowing another is a change to this rule. A product may keep a state register that lists every
   piece; one that does keeps it complete, and the state-register check enforces it. A product
   without a register is not out of compliance.
3. **Hand edits are first-class.** Any editor may change any file at any time. The app detects,
   validates and records the change, never prevents it, and never reverts it without the person.
   An automatic write changes only the bytes it targets. A hand edit that would loosen a value the
   product keeps out of force until the person confirms it waits for the person in the app; it is
   neither applied nor discarded silently.
4. **Invalid stays visible.** A file that is invalid, unreadable, of a newer version or unavailable
   is shown with its diagnostics. It is never replaced by a cached copy, read as empty or dropped.
5. **Nothing derived is stored as truth.** Computed values are recomputed from the files. They are
   never written back as facts or kept as the only copy.
6. **No lock-in.** No account, no server, and no format without a published specification, inside
   the files or out. Copying or restoring files carries definitions, never trust. Uninstall and
   cleanup never remove or rewrite the person's files; in another program's file they change at
   most the entries the product added.
7. **Weakening this rule is gated.** A change to this text, new state outside the files, a changed
   class, or code that departs from it needs the owner's explicit sign-off under the Rules gate.
<!-- file-over-app: end -->
