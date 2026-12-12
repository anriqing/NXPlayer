import { Source } from '../model/Types';
import { SearchFilters } from '../utils/SearchMatch';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';

const TYPE_OPTIONS: string[] = ['mp4', 'mkv', 'ts', 'other'];
const DURATION_OPTIONS: string[] = ['<10', '10-30', '30-60', '>60', 'unknown'];
const DATE_OPTIONS: string[] = ['any', 'today', '7d', '30d', '1y'];

@Component
export struct SearchFilterSheet {
  filters: SearchFilters = {
    types: [], durations: [], date: 'any', sourceIds: [], onlyPlayable: false
  };
  sources: Source[] = [];
  onApply: (filters: SearchFilters) => void = (filters: SearchFilters) => {};
  onClose: () => void = () => {};
  @StorageProp('isDark') isDark: boolean = false;
  @State types: string[] = [];
  @State durations: string[] = [];
  @State date: string = 'any';
  @State sourceIds: string[] = [];
  @State onlyPlayable: boolean = false;

  aboutToAppear(): void {
    this.types = this.filters.types.slice();
    this.durations = this.filters.durations.slice();
    this.date = this.filters.date;
    this.sourceIds = this.filters.sourceIds.slice();
    this.onlyPlayable = this.filters.onlyPlayable;
  }

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }

  private toggle(list: string[], value: string): string[] {
    return list.includes(value) ? list.filter((item: string) => item !== value) : list.concat([value]);
  }

  private typeLabel(value: string): string {
    return value === 'other' ? '其他' : value.toUpperCase();
  }

  private durationLabel(value: string): string {
    if (value === '<10') { return '<10 分钟'; }
    if (value === '10-30') { return '10–30 分钟'; }
    if (value === '30-60') { return '30–60 分钟'; }
    return value === '>60' ? '>60 分钟' : '未知';
  }

  private dateLabel(value: string): string {
    if (value === 'today') { return '今天'; }
    if (value === '7d') { return '7 天'; }
    if (value === '30d') { return '30 天'; }
    return value === '1y' ? '1 年' : '不限';
  }

  @Builder
  private chip(label: string, active: boolean, action: () => void) {
    Button(label)
      .fontSize(12)
      .margin(4)
      .backgroundColor(active ? this.colors().accent : this.colors().surfaceAlt)
      .fontColor(active ? this.colors().onAccent : this.colors().textPrimary)
      .onClick(action)
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text('筛选').fontSize(18).fontWeight(FontWeight.Bold)
          .fontColor(this.colors().textPrimary).layoutWeight(1)
        Button('关闭').onClick(() => this.onClose())
      }.width('100%')

      Scroll() {
        Column({ space: 8 }) {
          Text('类型').fontSize(12).fontColor(this.colors().textSecondary).width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(TYPE_OPTIONS, (value: string) => {
              this.chip(this.typeLabel(value), this.types.includes(value), () => {
                this.types = this.toggle(this.types, value);
              })
            }, (value: string) => value)
          }.width('100%')

          Text('时长').fontSize(12).fontColor(this.colors().textSecondary).width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(DURATION_OPTIONS, (value: string) => {
              this.chip(this.durationLabel(value), this.durations.includes(value), () => {
                this.durations = this.toggle(this.durations, value);
              })
            }, (value: string) => value)
          }.width('100%')

          Text('日期').fontSize(12).fontColor(this.colors().textSecondary).width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(DATE_OPTIONS, (value: string) => {
              this.chip(this.dateLabel(value), this.date === value, () => {
                this.date = value;
              })
            }, (value: string) => value)
          }.width('100%')

          Text('来源').fontSize(12).fontColor(this.colors().textSecondary).width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.sources, (source: Source) => {
              this.chip(source.label, this.sourceIds.includes(source.id), () => {
                this.sourceIds = this.toggle(this.sourceIds, source.id);
              })
            }, (source: Source) => source.id)
          }.width('100%')

          Row({ space: 12 }) {
            Text('仅显示可播放').fontSize(14).fontColor(this.colors().textPrimary)
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.onlyPlayable })
              .onChange((value: boolean) => this.onlyPlayable = value)
          }.width('100%')
        }.width('100%')
      }
      .constraintSize({ maxHeight: '58%' })

      Row({ space: 12 }) {
        Button('重置').layoutWeight(1).onClick(() => {
          this.types = [];
          this.durations = [];
          this.date = 'any';
          this.sourceIds = [];
          this.onlyPlayable = false;
        })
        Button('应用').layoutWeight(1).onClick(() => {
          this.onApply({
            types: this.types.slice(),
            durations: this.durations.slice(),
            date: this.date,
            sourceIds: this.sourceIds.slice(),
            onlyPlayable: this.onlyPlayable
          });
        })
      }.width('100%')
    }
    .padding(20)
    .width('90%')
    .backgroundColor(this.colors().surface)
    .borderRadius(12)
  }
}
