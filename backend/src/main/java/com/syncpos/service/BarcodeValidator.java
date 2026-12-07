package com.syncpos.service;

/**
 * Validates the numeric barcode and the EAN-13 check digit.
 */
public final class BarcodeValidator {

    private BarcodeValidator() {
    }

    /**
     * Checks an 8–13 digit barcode. A 13-digit value must have a valid EAN-13 check digit.
     *
     * @param barcode barcode value
     * @return true when valid
     */
    public static boolean isValid(String barcode) {
        if (barcode == null || !barcode.matches("[0-9]{8,13}")) {
            return false;
        }
        if (barcode.length() != 13) {
            return true;
        }
        int sum = 0;
        for (int index = 0; index < 12; index++) {
            int digit = barcode.charAt(index) - '0';
            sum += (index % 2 == 0) ? digit : digit * 3;
        }
        int expected = (10 - (sum % 10)) % 10;
        return expected == (barcode.charAt(12) - '0');
    }
}
