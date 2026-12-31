export interface RemarkPlurimathOptions {
  /** Input notation (default "latex"). */
  from?: string;
  /** Output notation (default "mathml"). */
  to?: string;
  /** Throw on the first formula that fails to convert (default false). */
  strict?: boolean;
  /** Fenced code block languages to convert (default ["math"]). */
  fenceLanguages?: string[];
}

export interface ConvertMathOptions {
  from?: string;
  to?: string;
  display?: boolean;
}

export function convertMath(source: string, options?: ConvertMathOptions): string;

export function transformTree(
  tree: object,
  options?: RemarkPlurimathOptions,
  file?: { message?: (message: string, node?: object) => void },
): object;

export default function remarkPlurimath(
  options?: RemarkPlurimathOptions,
): (tree: object, file?: object) => object;
