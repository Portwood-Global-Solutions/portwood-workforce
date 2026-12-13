// Downloads the org's GraphQL schema for codegen and editor tooling. A
// developer tool: it runs on your computer with the Salesforce CLI's login,
// never in the app.
//
//   npm run graphql:schema                    uses the CLI's default org
//   SF_TARGET_ORG=<alias> npm run graphql:schema
//   node scripts/get-graphql-schema.ts [output-path]
//
// The default output path is the schema location codegen.yml and
// .graphqlrc.yml expect.
import { writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { getOrgInfo } from '@salesforce/ui-bundle/app';
import {
  buildClientSchema,
  getIntrospectionQuery,
  printSchema,
  type IntrospectionQuery,
} from 'graphql';
import { pruneSchema } from '@graphql-tools/utils';

const DEFAULT_SCHEMA_PATH = '../../../../../../schema.graphql';

async function introspect(
  targetOrg: string | undefined
): Promise<IntrospectionQuery> {
  const orgInfo = await getOrgInfo(targetOrg);
  if (!orgInfo) {
    throw new Error(
      'Could not find a Salesforce org. Set SF_TARGET_ORG or a default org.'
    );
  }
  const { rawInstanceUrl, apiVersion, accessToken } = orgInfo;
  const response = await fetch(
    `${rawInstanceUrl}/services/data/v${apiVersion}/graphql`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
        'X-Chatter-Entity-Encoding': 'false',
      },
      body: JSON.stringify({
        query: getIntrospectionQuery(),
        variables: {},
        operationName: 'IntrospectionQuery',
      }),
    }
  );
  if (!response.ok) {
    throw new Error(
      `The org answered ${response.status} ${response.statusText}.`
    );
  }
  const body = (await response.json()) as { data: IntrospectionQuery };
  return body.data;
}

async function main(): Promise<void> {
  const outputPath = resolve(process.argv[2] ?? DEFAULT_SCHEMA_PATH);
  const schema = pruneSchema(
    buildClientSchema(await introspect(process.env.SF_TARGET_ORG))
  );
  writeFileSync(outputPath, printSchema(schema));
  process.stdout.write(`Schema saved to ${outputPath}\n`);
}

main().catch((error: unknown) => {
  process.stderr.write(
    `${error instanceof Error ? error.message : String(error)}\n`
  );
  process.exitCode = 1;
});
