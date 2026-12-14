/**
 * Reads a CSV file into a header and one value map per line. Part of the spreadsheet importer
 * (PW_ImportSheetsService).
 */
public inherited sharing class PW_ImportSheetsCsv {
    /** The most lines one file may hold. */
    public static final Integer MAX_ROWS = 5000;
    private static final String LABEL_BAD_FILE = 'PW_Error_Mig_Bad_File';

    /** The column names, in file order. */
    public final List<String> header = new List<String>();
    /** One map of column name to cell text per line. */
    public final List<Map<String, String>> rows = new List<Map<String, String>>();

    /**
     * Reads a base64 CSV file. Anything that is not text with a header and at least one row, or
     * that has more than 5000 rows, is a bad file.
     * @param base64 the file
     * @return this sheet, filled in
     */
    public PW_ImportSheetsCsv read(String base64) {
        List<List<String>> lines = lines(base64);
        if (lines.size() < 2 || lines.size() > MAX_ROWS + 1) {
            throw PW_Exception.validation(LABEL_BAD_FILE, 'Not a readable CSV file');
        }
        for (String column : lines.remove(0)) {
            header.add(column.trim());
        }
        for (List<String> line : lines) {
            Map<String, String> values = new Map<String, String>();
            for (Integer i = 0; i < Math.min(header.size(), line.size()); i++) {
                values.put(header[i], line[i]);
            }
            rows.add(values);
        }
        return this;
    }

    private static List<List<String>> lines(String base64) {
        try {
            String text = EncodingUtil.base64Decode(base64).toString().removeStart('﻿');
            if (text.contains('\u0000')) {
                return new List<List<String>>();
            }
            return text.contains('"') ? parse(text) : split(text);
        } catch (Exception error) {
            return new List<List<String>>();
        }
    }

    private static List<List<String>> split(String text) {
        List<List<String>> lines = new List<List<String>>();
        for (String line : text.split('\r?\n|\r')) {
            endLine(lines, line.split(',', -1), '\n');
        }
        return lines;
    }

    private static List<List<String>> parse(String text) {
        List<List<String>> lines = new List<List<String>>();
        List<String> line = new List<String>();
        String cell = '';
        Boolean quoted = false;
        Integer i = 0;
        while (i < text.length()) {
            String ch = text.substring(i, i + 1);
            i++;
            if (quoted && ch == '"' && text.substring(i, Math.min(i + 1, text.length())) == '"') {
                cell += '"';
                i++;
            } else if (ch == '"') {
                quoted = !quoted;
            } else if (quoted || !isBreak(ch)) {
                cell += ch;
            } else {
                line.add(cell);
                cell = '';
                endLine(lines, line, ch);
                line = ch == ',' ? line : new List<String>();
            }
        }
        line.add(cell);
        endLine(lines, line, '\n');
        return lines;
    }

    private static Boolean isBreak(String ch) {
        return ch == ',' || ch == '\n' || ch == '\r';
    }

    private static void endLine(List<List<String>> lines, List<String> line, String ch) {
        Boolean blank = line.size() == 1 && String.isBlank(line[0]);
        if (ch != ',' && !blank) {
            lines.add(line);
        }
    }
}
