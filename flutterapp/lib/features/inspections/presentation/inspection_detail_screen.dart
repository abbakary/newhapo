import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:open_filex/open_filex.dart';

import '../../auth/presentation/session_controller.dart';
import '../data/inspections_repository.dart';
import '../data/models.dart';

class InspectionDetailScreen extends StatefulWidget {
  const InspectionDetailScreen({required this.summary, super.key});

  final InspectionSummaryModel summary;

  @override
  State<InspectionDetailScreen> createState() => _InspectionDetailScreenState();
}

class _InspectionDetailScreenState extends State<InspectionDetailScreen> {
  Future<InspectionDetailModel>? _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<InspectionDetailModel> _load() async {
    final repo = context.read<InspectionsRepository>();
    return repo.fetchInspectionDetail(widget.summary.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inspection Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.description_outlined),
            tooltip: 'View HTML report',
            onPressed: () => _openReport(context),
          ),
          IconButton(
            icon: const Icon(Icons.picture_as_pdf_outlined),
            tooltip: 'Download PDF',
            onPressed: () => _downloadPdf(context),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<InspectionDetailModel>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (!snapshot.hasData) {
              return const Center(child: Text('Failed to load inspection.'));
            }
            final detail = snapshot.data!;
            return _DetailView(detail: detail);
          },
        ),
      ),
    );
  }

  Future<void> _openReport(BuildContext context) async {
    final repo = context.read<InspectionsRepository>();
    final html = await repo.fetchReportHtml(widget.summary.id);
    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _ReportHtmlScreen(html: html),
      ),
    );
  }

  Future<void> _downloadPdf(BuildContext context) async {
    final repo = context.read<InspectionsRepository>();
    try {
      final path = await repo.downloadReportPdf(widget.summary.id);
      if (!context.mounted) return;
      if (path == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No PDF available.')));
        return;
      }
      await OpenFilex.open(path);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to download PDF')));
    }
  }
}

class _ReportHtmlScreen extends StatelessWidget {
  const _ReportHtmlScreen({required this.html});

  final String html;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Report')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SelectableText(html.isEmpty ? 'No report available.' : html),
        ),
      ),
    );
  }
}

class _DetailView extends StatelessWidget {
  const _DetailView({required this.detail});

  final InspectionDetailModel detail;

  @override
  Widget build(BuildContext context) {
    final repo = context.read<InspectionsRepository>();
    final createdLabel = DateFormat.yMMMd().add_jm().format(detail.createdAt);
    final groups = _buildGroups(detail.responses);
    final totalResponses = detail.responses.length;
    final passCount = detail.responses.where((response) => response.result == 'pass').length;
    final failCount = detail.responses.where((response) => response.result == 'fail').length;
    final naCount = totalResponses - passCount - failCount;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (detail.customerReport != null) ...[
          _CustomerReportCard(report: detail.customerReport!),
          const SizedBox(height: 16),
        ],
        _OverviewCard(
          reference: detail.reference,
          vehicle: detail.vehicle,
          customer: detail.customer,
          status: detail.status,
          createdAtLabel: createdLabel,
          odometer: detail.odometerReading,
          generalNotes: detail.generalNotes,
          passCount: passCount,
          failCount: failCount,
          naCount: naCount,
        ),
        const SizedBox(height: 16),
        if (groups.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'No checklist responses recorded for this inspection.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
          )
        else
          ...groups.map(
            (group) => _CategorySection(
              title: group.title,
              responses: group.responses,
              resolve: repo.resolveMediaUrl,
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  List<_CategoryGroup> _buildGroups(List<InspectionDetailItemModel> responses) {
    final grouped = <String, List<InspectionDetailItemModel>>{};
    for (final response in responses) {
      final category = response.checklistItem.categoryName.isNotEmpty ? response.checklistItem.categoryName : 'Other';
      grouped.putIfAbsent(category, () => <InspectionDetailItemModel>[]).add(response);
    }
    final entries = grouped.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    return entries.map((entry) => _CategoryGroup(title: entry.key, responses: entry.value)).toList();
  }
}

class _CategoryGroup {
  const _CategoryGroup({required this.title, required this.responses});

  final String title;
  final List<InspectionDetailItemModel> responses;
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.reference,
    required this.vehicle,
    required this.customer,
    required this.status,
    required this.createdAtLabel,
    required this.odometer,
    required this.generalNotes,
    required this.passCount,
    required this.failCount,
    required this.naCount,
  });

  final String reference;
  final VehicleModel vehicle;
  final CustomerModel customer;
  final String status;
  final String createdAtLabel;
  final int odometer;
  final String generalNotes;
  final int passCount;
  final int failCount;
  final int naCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vehicleLabel = vehicle.licensePlate.isNotEmpty ? vehicle.licensePlate : vehicle.vin;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Reference: $reference',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                _StatusChip(status: status),
              ],
            ),
            const SizedBox(height: 12),
            _InfoRow(
              icon: Icons.directions_car_filled_outlined,
              label: 'Vehicle',
              value: '$vehicleLabel • ${vehicle.make} ${vehicle.model} (${vehicle.year})',
            ),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.badge_outlined,
              label: 'Customer',
              value: customer.legalName.isNotEmpty ? customer.legalName : '—',
            ),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.speed_outlined,
              label: 'Odometer',
              value: '$odometer miles',
            ),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.calendar_month_outlined,
              label: 'Created',
              value: createdAtLabel,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MetricChip(
                  icon: Icons.task_alt,
                  label: '$passCount Pass',
                  color: theme.colorScheme.primary,
                ),
                _MetricChip(
                  icon: Icons.warning_amber_rounded,
                  label: '$failCount Fail',
                  color: theme.colorScheme.error,
                ),
                if (naCount > 0)
                  _MetricChip(
                    icon: Icons.horizontal_rule,
                    label: '$naCount N/A',
                    color: theme.colorScheme.secondary,
                  ),
              ],
            ),
            if (generalNotes.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('General Notes', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(
                generalNotes,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                value,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final normalized = status.replaceAll('_', ' ');
    final lower = normalized.toLowerCase();
    Color color;
    if (lower.contains('fail') || lower.contains('rejected')) {
      color = theme.colorScheme.error;
    } else if (lower.contains('completed') || lower.contains('submitted')) {
      color = theme.colorScheme.primary;
    } else {
      color = theme.colorScheme.secondary;
    }
    return Chip(
      label: Text(
        normalized.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: color.withOpacity(0.12),
      side: BorderSide(color: color.withOpacity(0.3)),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icon, size: 16, color: color),
      label: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
            ),
      ),
      backgroundColor: color.withOpacity(0.12),
      side: BorderSide(color: color.withOpacity(0.2)),
    );
  }
}

class _CustomerReportCard extends StatelessWidget {
  const _CustomerReportCard({required this.report});

  final CustomerReportModel report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Customer Summary', style: theme.textTheme.titleMedium),
            if (report.summary.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(report.summary, style: theme.textTheme.bodyMedium),
            ],
            if (report.recommendedActions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Recommended actions', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(report.recommendedActions, style: theme.textTheme.bodyMedium),
            ],
            if (report.publishedAt != null) ...[
              const SizedBox(height: 12),
              Text(
                'Published: ${DateFormat.yMMMd().add_jm().format(report.publishedAt!)}',
                style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategorySection extends StatelessWidget {
  const _CategorySection({
    required this.title,
    required this.responses,
    required this.resolve,
  });

  final String title;
  final List<InspectionDetailItemModel> responses;
  final String Function(String) resolve;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final failCount = responses.where((response) => response.result == 'fail').length;
    final passCount = responses.where((response) => response.result == 'pass').length;
    final naCount = responses.length - failCount - passCount;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MetricChip(
                  icon: Icons.task_alt,
                  label: '$passCount Pass',
                  color: theme.colorScheme.primary,
                ),
                _MetricChip(
                  icon: Icons.warning_amber_rounded,
                  label: '$failCount Fail',
                  color: theme.colorScheme.error,
                ),
                if (naCount > 0)
                  _MetricChip(
                    icon: Icons.horizontal_rule,
                    label: '$naCount N/A',
                    color: theme.colorScheme.secondary,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ..._buildFindings(),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildFindings() {
    final widgets = <Widget>[];
    for (var index = 0; index < responses.length; index++) {
      if (index > 0) {
        widgets.add(const Divider(height: 24));
      }
      widgets.add(_FindingTile(response: responses[index], resolve: resolve));
    }
    return widgets;
  }
}

class _FindingTile extends StatelessWidget {
  const _FindingTile({required this.response, required this.resolve});

  final InspectionDetailItemModel response;
  final String Function(String) resolve;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final description = response.checklistItem.description;
    final photos = response.photoPaths;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(response.checklistItem.title, style: theme.textTheme.titleSmall),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            _ResultChip(result: response.result),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.bar_chart, size: 16, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Text('Severity ${response.severity}/5', style: theme.textTheme.bodyMedium),
          ],
        ),
        if (response.notes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Notes', style: theme.textTheme.labelSmall),
          const SizedBox(height: 4),
          Text(response.notes, style: theme.textTheme.bodyMedium),
        ],
        if (photos.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: photos
                .map((path) => _PhotoThumbnail(url: resolve(path)))
                .toList(),
          ),
        ],
      ],
    );
  }
}

class _ResultChip extends StatelessWidget {
  const _ResultChip({required this.result});

  final String result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final normalized = result.toLowerCase();
    Color background;
    Color foreground;
    IconData icon;
    switch (normalized) {
      case 'fail':
        background = theme.colorScheme.error.withOpacity(0.12);
        foreground = theme.colorScheme.error;
        icon = Icons.close;
        break;
      case 'not_applicable':
        background = theme.colorScheme.secondaryContainer;
        foreground = theme.colorScheme.onSecondaryContainer;
        icon = Icons.horizontal_rule;
        break;
      default:
        background = theme.colorScheme.primaryContainer;
        foreground = theme.colorScheme.onPrimaryContainer;
        icon = Icons.task_alt;
        break;
    }
    return Chip(
      avatar: Icon(icon, size: 16, color: foreground),
      label: Text(
        normalized.replaceAll('_', ' ').toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: background,
      side: BorderSide(color: foreground.withOpacity(0.2)),
    );
  }
}

class _PhotoThumbnail extends StatelessWidget {
  const _PhotoThumbnail({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: () => _showPreview(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: Image.network(
            url,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, progress) {
              if (progress == null) {
                return child;
              }
              return Container(
                color: theme.colorScheme.surfaceVariant,
                child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
              );
            },
            errorBuilder: (_, __, ___) => Container(
              color: theme.colorScheme.errorContainer,
              alignment: Alignment.center,
              child: Icon(Icons.broken_image_outlined, color: theme.colorScheme.onErrorContainer),
            ),
          ),
        ),
      ),
    );
  }

  void _showPreview(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: InteractiveViewer(
          minScale: 0.8,
          maxScale: 4,
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: Image.network(url, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}
