const ID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

export function isId(value: string | undefined): value is string {
  return typeof value === "string" && ID_PATTERN.test(value);
}
