import 'dart:convert';
import 'dart:io';

import 'package:mcp_server/mcp_server.dart';

import 'serve_bundle.dart';

/// scale_server — a counter scale that prints a price label.
///
/// The failure this is built against is the one every shop that weighs things
/// eventually hits: at the end of the day the labels and the till do not add
/// up to the same number, and it is out by a few cents with no way to
/// find where.
///
/// It happens because the price gets computed twice. Once to print, rounded to
/// something a customer can pay, and once to record, from the raw weight. Both
/// are defensible and they are not equal.
///
/// So here it is computed once. [priceFor] is the only place a price is made,
/// and the ledger stores exactly what the label said.
void main(List<String> args) async {
  // Relative paths below are the server folder's, wherever the server is started from.
  Directory.current = File.fromUri(Platform.script).parent.parent;
  const config = McpServerConfig(
    name: 'Counter Scale',
    version: '1.0.3',
    capabilities: ServerCapabilities(
      tools: ToolsCapability(listChanged: true),
      resources: ResourcesCapability(listChanged: true),
    ),
  );
  final server = McpServer.createServer(config);
  ScaleServer(server).register();
  // The screen next door: AppPlayer reads it from here and sends the pages'
  // tool calls back to the tools above.
  registerBundleUi(server, '../scale.mbd');
  final transport = McpServer.createStdioTransport().get();
  server.connect(transport);
  // A stdio server lives as long as its client: when the client closes
  // the connection, the process ends with it.
  await transport.onClose;
  exit(0);
}

/// A product sold by weight.
class Product {
  const Product(this.code, this.name, this.centsPer100g);

  final String code;
  final String name;
  final int centsPer100g;
}

/// One label that was printed, and therefore one thing a customer paid.
class Sale {
  Sale(this.code, this.name, this.grams, this.cents);

  final String code;
  final String name;
  final int grams;
  final int cents;
}

class ScaleServer {
  ScaleServer(this.server);

  final Server server;

  static const _catalogue = [
    Product('PORK', 'Pork belly', 298),
    Product('BEEF', 'Beef brisket', 415),
    Product('SIDE', 'Seasoned greens', 124),
  ];

  /// What a customer can actually hand over. Anything finer than this has to
  /// be resolved before the label is printed, not after.
  static const _payableStep = 1; // cents

  /// Raw frames from the scale, in grams. A real scale sends these over a
  /// serial line; here they are handed in so the run is reproducible.
  int _grams = 0;
  Product _product = _catalogue.first;

  final _sales = <Sale>[];

  /// The only place a price is made.
  ///
  /// Rounds to what somebody can pay, once. Every other number in this server
  /// — the label, the ledger, the day total — comes from this and never from
  /// a second pass over the weight.
  static int priceFor(Product p, int grams) {
    final exact = p.centsPer100g * grams / 100;
    return (exact / _payableStep).round() * _payableStep;
  }

  void register() {
    server.addTool(
      name: 'scale.state',
      description: 'What is on the pan and what the label would say',
      inputSchema: const {'type': 'object', 'properties': {}},
      handler: (args) async => _state(),
    );

    server.addTool(
      name: 'scale.put',
      description: 'Put something on the pan (grams, as the scale reports it)',
      inputSchema: const {
        'type': 'object',
        'properties': {
          'code': {'type': 'string'},
          'grams': {'type': 'integer'},
        },
        'required': ['code', 'grams'],
      },
      handler: (args) async {
        final code = args['code'] as String;
        final found = _catalogue.where((p) => p.code == code).toList();
        if (found.isEmpty) return _state(notice: 'no product $code');
        _product = found.first;
        if (((args['grams'] as num).toInt()) <= 0) return _state(notice: 'refused: put something on the pan');
        _grams = (args['grams'] as num).toInt();
        return _state(notice: 'on the pan: ${_product.name} $_grams g');
      },
    );

    server.addTool(
      name: 'scale.print',
      description: 'Print the label and record the sale',
      inputSchema: const {'type': 'object', 'properties': {}},
      handler: (args) async {
        if (_grams <= 0) return _state(notice: 'nothing on the pan');
        // One call, one number. The label and the ledger row are the same
        // integer, so there is nothing for them to disagree about.
        final cents = priceFor(_product, _grams);
        _sales.add(Sale(_product.code, _product.name, _grams, cents));
        final printed = _grams;
        _grams = 0;
        return _state(notice: 'printed $printed g -> \$${(cents / 100).toStringAsFixed(2)}');
      },
    );

    server.addTool(
      name: 'scale.day',
      description: "Today's labels and what they add up to",
      inputSchema: const {'type': 'object', 'properties': {}},
      handler: (args) async => _state(),
    );
  }

  CallToolResult _state({String notice = ''}) {
    final live = _grams > 0 ? priceFor(_product, _grams) : 0;
    final exact = _product.centsPer100g * _grams / 100;
    final total = _sales.fold<int>(0, (a, s) => a + s.cents);

    return CallToolResult(content: [
      TextContent(
        text: jsonEncode({
          'product': _product.name,
          'per100g': '\$${(_product.centsPer100g / 100).toStringAsFixed(2)} / 100 g',
          'grams': '$_grams g',
          'exact': _grams > 0 ? (exact / 100).toStringAsFixed(3) : '-',
          'label': _grams > 0 ? '\$${(live / 100).toStringAsFixed(2)}' : '-',
          // What the rounding actually did, in cents, said out loud. A shop
          // that rounds without showing it is a shop that argues later.
          'roundedBy': _grams > 0
              ? '${(live - exact).toStringAsFixed(2)} cent to the nearest cent'
              : '-',
          'rows': [
            for (final s in _sales)
              {
                'name': s.name,
                'grams': '${s.grams} g',
                'price': '\$${(s.cents / 100).toStringAsFixed(2)}',
              },
          ],
          'count': _sales.length,
          // The rule a weighed-goods counter runs by, printed where both the
          // clerk and the customer can read it.
          'scaleRule': 'Weighed on a certified scale · price rounded to the '
              'payable step, never the weight',
          'total': '\$${(total / 100).toStringAsFixed(2)}',
          'notice': notice,
        }),
      )
    ]);
  }
}
