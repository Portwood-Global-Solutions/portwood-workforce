// A small XML writer for Salesforce source-format metadata: four-space indents, elements in the order given.

export type XmlValue = string | number | boolean;
export type XmlNode = readonly [string, XmlValue | readonly XmlNode[] | undefined];

const INDENT = '    ';

/** Escapes text for an XML element body. */
export function escapeXml(text: string): string {
    return text
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;')
        .replace(/'/g, '&apos;');
}

function render(node: XmlNode, depth: number): string[] {
    const [name, value] = node;
    const pad = INDENT.repeat(depth);
    if (value === undefined) {
        return [];
    }
    if (Array.isArray(value)) {
        const children = (value as readonly XmlNode[]).flatMap((child) => render(child, depth + 1));
        return [`${pad}<${name}>`, ...children, `${pad}</${name}>`];
    }
    return [`${pad}<${name}>${escapeXml(String(value))}</${name}>`];
}

/**
 * Builds a full metadata document. The GENERATED comment sits inside the root element: the Salesforce CLI
 * cannot convert child files such as fields when a comment comes before the root.
 */
export function xmlDocument(root: string, children: readonly XmlNode[], header: string, rootAttributes = ''): string {
    const body = children.flatMap((child) => render(child, 1));
    return [
        '<?xml version="1.0" encoding="UTF-8"?>',
        `<${root} xmlns="http://soap.sforce.com/2006/04/metadata"${rootAttributes}>`,
        `${INDENT}<!-- ${header} -->`,
        ...body,
        `</${root}>`,
        ''
    ].join('\n');
}

/** Renders one element as raw lines, for the few places that need attributes. */
export function rawElement(depth: number, line: string): string {
    return `${INDENT.repeat(depth)}${line}`;
}
