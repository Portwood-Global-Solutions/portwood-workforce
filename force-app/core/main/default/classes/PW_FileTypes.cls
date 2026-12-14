/**
 * Names a file's type from its first bytes, never from its name (A41, RT-31). Only documents and
 * pictures a reviewer can open safely are known: PDF, PNG, JPEG, GIF, and HEIC. Anything else, such
 * as an HTML page, an SVG with script, or a program, is unknown, whatever its name says, and the
 * caller refuses it. Only the start of the file is read, so a large file costs little heap.
 */
public inherited sharing class PW_FileTypes {
    /** A PDF document. */
    public static final String PDF = 'pdf';
    /** A PNG picture. */
    public static final String PNG = 'png';
    /** A JPEG picture. */
    public static final String JPEG = 'jpg';
    /** A GIF picture. */
    public static final String GIF = 'gif';
    /** A HEIC picture, as phones take them. */
    public static final String HEIC = 'heic';

    // Base64 characters read: 16 characters are 12 bytes, enough for every type below.
    private static final Integer HEAD_CHARACTERS = 16;
    // The first bytes of each type, in hex.
    private static final Map<String, String> TYPE_BY_LEADING_HEX = new Map<String, String>{
        '255044462d' => PDF,
        '89504e470d0a1a0a' => PNG,
        'ffd8ff' => JPEG,
        '474946383761' => GIF,
        '474946383961' => GIF
    };
    // A HEIC file is an ISO box: 4 bytes of size, then ftyp, then the brand.
    private static final String FILE_TYPE_BOX = '66747970';
    private static final Set<String> HEIC_BRANDS = new Set<String>{
        '68656963', // heic
        '68656978', // heix
        '68657663', // hevc
        '68657678', // hevx
        '6865696d', // heim
        '68656973', // heis
        '6d696631' // mif1
    };

    /**
     * The type of a file sent as base64 text, read from its first bytes.
     * @param base64 the file's content as base64
     * @return PDF, PNG, JPEG, GIF, or HEIC, or null for anything else
     */
    public static String ofBase64(String base64) {
        if (String.isBlank(base64)) {
            return null;
        }
        String head = base64.left(HEAD_CHARACTERS);
        try {
            return ofHex(EncodingUtil.convertToHex(EncodingUtil.base64Decode(head)));
        } catch (Exception notBase64) {
            return null;
        }
    }

    /**
     * The type of a file's first bytes.
     * @param head the file's first bytes; the first 12 are enough
     * @return PDF, PNG, JPEG, GIF, or HEIC, or null for anything else
     */
    public static String ofBytes(Blob head) {
        return head == null ? null : ofHex(EncodingUtil.convertToHex(head));
    }

    private static String ofHex(String hex) {
        for (String leading : TYPE_BY_LEADING_HEX.keySet()) {
            if (hex.startsWith(leading)) {
                return TYPE_BY_LEADING_HEX.get(leading);
            }
        }
        // Apex names ignore case, so this is not called heic: that would hide the HEIC constant.
        Boolean isoPicture =
            hex.length() >= 24 &&
            hex.substring(8, 16) == FILE_TYPE_BOX &&
            HEIC_BRANDS.contains(hex.substring(16, 24));
        return isoPicture ? HEIC : null;
    }
}
