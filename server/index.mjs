import { createNoKingServer } from './app.mjs';

const port = parseInt(process.env.PORT || '3001', 10);
const host = process.env.HOST || '0.0.0.0';

const { server, close } = createNoKingServer({
  dbPath: process.env.DATABASE_PATH,
  staticRoot: process.cwd(),
});

server.listen(port, host, () => {
  console.log(`⚡ NoKing Server listening on http://${host}:${port}`);
});

for (const sig of ['SIGINT', 'SIGTERM']) {
  process.on(sig, async () => {
    await close();
    process.exit(0);
  });
}
