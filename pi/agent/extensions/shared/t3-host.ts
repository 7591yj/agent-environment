export function isHostedInT3Code(env: NodeJS.ProcessEnv = process.env) {
  return Boolean(env.T3_PI_RUNTIME_MODE || env.T3CODE_THREAD_ID);
}
