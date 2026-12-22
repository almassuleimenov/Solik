import type { NextConfig } from "next";

const config: NextConfig = {
  poweredByHeader: false,
  // Next иначе сам создаёт AGENTS.md в проекте.
  agentRules: false,
  // Значок разработки ложится на нижние вкладки.
  devIndicators: false,
  serverExternalPackages: ["@libsql/client", "libsql"],
  turbopack: { root: import.meta.dirname },
  headers: async () => [
    {
      source: "/:path*",
      headers: [
        { key: "X-Content-Type-Options", value: "nosniff" },
        { key: "Referrer-Policy", value: "no-referrer" },
        { key: "Strict-Transport-Security", value: "max-age=31536000" },
      ],
    },
  ],
};
export default config;
