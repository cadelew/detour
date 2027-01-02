import { ApiError } from "../core.js";

function bad(): never {
  throw new ApiError(422, "invalid", "Photo must be a JPEG");
}

/**
 * Returns the JPEG without APP1–APP15 (except ICC in APP2 and Adobe in APP14) or comments, so
 * EXIF, GPS and XMP never reach the crew even if a client forgets to strip them.
 */
export function stripJpegMetadata(input: Buffer): Buffer {
  if (input.length < 4 || input[0] !== 0xff || input[1] !== 0xd8) bad();
  const kept: Buffer[] = [input.subarray(0, 2)];
  let offset = 2;
  while (offset + 4 <= input.length) {
    if (input[offset] !== 0xff) bad();
    const marker = input[offset + 1]!;
    if (marker === 0xff) {
      offset += 1;
      continue;
    }
    const length = input.readUInt16BE(offset + 2);
    const end = offset + 2 + length;
    if (length < 2 || end > input.length) bad();
    if (marker === 0xda) {
      // Compressed data follows. Drop anything appended after the final end-of-image marker.
      const eoi = input.lastIndexOf(Buffer.from([0xff, 0xd9]));
      if (eoi < end) bad();
      kept.push(input.subarray(offset, eoi + 2));
      return Buffer.concat(kept);
    }
    const segment = input.subarray(offset, end);
    const isApp = marker >= 0xe1 && marker <= 0xef;
    const isIcc = marker === 0xe2 && segment.subarray(4, 15).toString("latin1") === "ICC_PROFILE";
    const isAdobe = marker === 0xee;
    if ((!isApp || isIcc || isAdobe) && marker !== 0xfe) kept.push(segment);
    offset = end;
  }
  bad();
}
