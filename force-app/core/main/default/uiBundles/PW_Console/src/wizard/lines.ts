/**
 * The names typed one per line in a wizard's text box (roles, event parts):
 * trimmed, blank lines left out, and repeats left out whatever their case.
 */
export function uniqueLines(text: string | undefined): string[] {
  const seen = new Set<string>();
  const names: string[] = [];
  for (const line of (text ?? '').split(/\r?\n/)) {
    const name = line.trim();
    const folded = name.toLocaleLowerCase();
    if (name && !seen.has(folded)) {
      seen.add(folded);
      names.push(name);
    }
  }
  return names;
}
