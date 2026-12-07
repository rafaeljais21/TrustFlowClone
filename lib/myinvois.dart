/// An order's e-invoice as data, in the UBL 2.1 JSON layout used by LHDN's
/// MyInvois (document version 1.0, unsigned).
///
/// The buyer is recorded the way LHDN records the general public on a
/// consolidated e-invoice, because the app does not collect the IC number or
/// TIN, address and phone that a named buyer needs.
///
/// This file is not submitted to LHDN and has not been validated by it. The
/// shop's tax numbers below are placeholders.
library;

import 'dart:convert';

import 'models.dart';
import 'pdf_documents.dart';

/// Replace with the shop's real registration details before any real use.
const kSellerTin = 'C0000000000';
const kSellerBrn = '000000000000';
const kSellerPhone = '+60000000000';

/// LHDN's TIN for the general public on a consolidated e-invoice.
const kGeneralPublicTin = 'EI00000000010';

List<Map<String, Object>> _text(Object value, [Map<String, String> attributes = const {}]) => [
  {'_': value, ...attributes},
];

/// Money rounded to sen, so sums never show floating point noise.
double _sen(double value) => (value * 100).round() / 100;

List<Map<String, Object>> _money(double value) => _text(_sen(value), const {'currencyID': 'MYR'});

Map<String, Object> _party({
  required String name,
  required String tin,
  required String idType,
  required String id,
  required String address,
  required String city,
  required String postcode,
  required String state,
  required String phone,
  Map<String, Object> extra = const {},
}) => {
  'Party': [
    {
      ...extra,
      'PartyIdentification': [
        // TTX is tourism tax: "NA" for a business not registered for it.
        for (final (scheme, value) in [('TIN', tin), (idType, id), ('SST', 'NA'), ('TTX', 'NA')])
          {
            'ID': _text(value, {'schemeID': scheme}),
          },
      ],
      'PostalAddress': [
        {
          'CityName': _text(city),
          'PostalZone': _text(postcode),
          'CountrySubentityCode': _text(state),
          'AddressLine': [
            {'Line': _text(address)},
          ],
          'Country': [
            {
              'IdentificationCode': _text('MYS', const {'listID': 'ISO3166-1', 'listAgencyID': '6'}),
            },
          ],
        },
      ],
      'PartyLegalEntity': [
        {'RegistrationName': _text(name)},
      ],
      'Contact': [
        {'Telephone': _text(phone)},
      ],
    },
  ],
};

/// [type] is LHDN's tax type: 01 sales tax, 06 not applicable.
List<Map<String, Object>> _taxTotal(List<({double taxable, double tax, String type})> parts) => [
  {
    'TaxAmount': _money(parts.fold(0, (sum, p) => sum + p.tax)),
    'TaxSubtotal': [
      for (final p in parts)
        {
          'TaxableAmount': _money(p.taxable),
          'TaxAmount': _money(p.tax),
          if (p.tax > 0) 'Percent': _text(_sen(p.tax / p.taxable * 100)),
          'TaxCategory': [
            {
              'ID': _text(p.type),
              'TaxScheme': [
                {
                  'ID': _text('OTH', const {'schemeID': 'UN/ECE 5153', 'schemeAgencyID': '6'}),
                },
              ],
            },
          ],
        },
    ],
  },
];

Map<String, Object> buildMyInvois(ShopOrder order) {
  final issued = order.created.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');

  final lines = [
    (description: order.title, amount: order.subtotal, tax: order.tax),
    if (order.delivery > 0) (description: 'Delivery', amount: order.delivery, tax: 0.0),
  ];
  final taxes = [for (final l in lines) (taxable: l.amount, tax: l.tax, type: l.tax > 0 ? '01' : '06')];
  final beforeTax = order.subtotal + order.delivery;

  return {
    '_D': 'urn:oasis:names:specification:ubl:schema:xsd:Invoice-2',
    '_A': 'urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2',
    '_B': 'urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2',
    'Invoice': [
      {
        'ID': _text(documentNumber(DocType.invoice, order)),
        'IssueDate': _text('${issued.year}-${two(issued.month)}-${two(issued.day)}'),
        'IssueTime': _text('${two(issued.hour)}:${two(issued.minute)}:${two(issued.second)}Z'),
        'InvoiceTypeCode': _text('01', const {'listVersionID': '1.0'}),
        'DocumentCurrencyCode': _text('MYR'),
        'TaxCurrencyCode': _text('MYR'),
        'AccountingSupplierParty': [
          _party(
            name: kShop.name,
            tin: kSellerTin,
            idType: 'BRN',
            id: kSellerBrn,
            address: 'Jalan Perdana 3, Parit Raja',
            city: 'Batu Pahat',
            postcode: '86400',
            state: '01', // Johor
            phone: kSellerPhone,
            extra: {
              // MSIC 18110: printing.
              'IndustryClassificationCode': _text('18110', const {'name': 'Printing'}),
            },
          ),
        ],
        'AccountingCustomerParty': [
          _party(
            name: "Consolidated Buyer's",
            tin: kGeneralPublicTin,
            idType: 'BRN',
            id: 'NA',
            address: 'NA',
            city: '',
            postcode: '',
            state: '17', // Not applicable
            phone: 'NA',
          ),
        ],
        'TaxTotal': _taxTotal(taxes),
        'LegalMonetaryTotal': [
          {
            'LineExtensionAmount': _money(beforeTax),
            'TaxExclusiveAmount': _money(beforeTax),
            'TaxInclusiveAmount': _money(order.total),
            'PayableAmount': _money(order.total),
          },
        ],
        'InvoiceLine': [
          for (final (i, line) in lines.indexed)
            {
              'ID': _text('${i + 1}'),
              // The order keeps one total per job, so each line is one job.
              'InvoicedQuantity': _text(1, const {'unitCode': 'C62'}),
              'LineExtensionAmount': _money(line.amount),
              'TaxTotal': _taxTotal([taxes[i]]),
              'Item': [
                {
                  'CommodityClassification': [
                    {
                      // 004: consolidated e-invoice.
                      'ItemClassificationCode': _text('004', const {'listID': 'CLASS'}),
                    },
                  ],
                  'Description': _text(line.description),
                },
              ],
              'Price': [
                {'PriceAmount': _money(line.amount)},
              ],
              'ItemPriceExtension': [
                {'Amount': _money(line.amount)},
              ],
            },
        ],
      },
    ],
  };
}

String myInvoisJson(ShopOrder order) => const JsonEncoder.withIndent('  ').convert(buildMyInvois(order));
