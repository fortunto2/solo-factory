// The two Node modules the worker uses, typed by hand: the plugin has no node_modules.
declare module 'node:child_process' {
  type Done = (error: (Error & { code?: number | string }) | null, stdout: string, stderr: string) => void
  export function execFile(
    file: string,
    args: string[],
    options: { timeout?: number; maxBuffer?: number },
    done: Done
  ): { stdin: { end(data?: string): void } | null }
}
declare module 'node:os' {
  export function homedir(): string
}
declare module 'node:fs' {
  export function existsSync(path: string): boolean
  export function appendFileSync(path: string, data: string): void
  export function mkdirSync(path: string, options: { recursive: boolean }): void
}
