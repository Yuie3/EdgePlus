// EdgePlus — 在舊版 iOS Edge 的收藏夾清單，為每個資料夾列顯示「遞迴網頁數量 (N)」
//
// 需求：資料夾本身不計，只數網頁(URL)，一路往下層數到葉節點。
//
// 收藏夾 UI 是 Chromium 原生書籤介面（Edge 沿用類名）。每一列的 model item 是
// BookmarksHomeNodeItem：它存著 C++ 節點（bookmarkNode），並自己 configureCell:withStyler:
// 來填 TableViewBookmarksFolderCell（資料夾）或 URL cell。故只需 hook 這一個方法，
// 即可同時拿到「節點」與「cell」。
//
// 書籤的 C++ 符號被 strip，無法用符號呼叫 BookmarkNode/BookmarkModel；但目標二進位永久鎖
// 125.0.2535.96（機器無法升 iOS 18 故無法更新 Edge），所以改用「固定偏移」直接讀節點欄位：
//
//   BookmarkNode::type_   @ 0xf8 (int32)  URL=0, FOLDER=1
//       — 由 -[BookmarksHomeViewController isUrlOrFolder:] 反組譯 `ldr w8,[x2,#0xf8]; cmp #2; cset lo` 確認。
//   children_ vector      @ 0x40         begin@+0x40, end@+0x48；子數=(end-begin)/8，
//       元素為 unique_ptr<BookmarkNode>（即裸指標）
//       — 由 -[BookmarksHomeMediator hasBookmarksOrFoldersInModel:] 的 `ldp x8,x9,[x0,#0x40]; cmp` 確認。

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <stddef.h>

// ── BookmarkNode 固定偏移（見檔頭推導）──────────────────────────────
static const ptrdiff_t kTypeOff     = 0xf8;  // type_ (int32): URL=0, FOLDER=1
static const ptrdiff_t kChildrenOff = 0x40;  // children_ vector: begin@+0x40, end@+0x48

enum { kNodeTypeURL = 0, kNodeTypeFolder = 1 };

// label 認領用的 tag（隨手取一個不易撞的值）。
static const NSInteger kEPLabelTag = 0x45504331; // 'EPC1'

// 讀節點的 type_，附基本防呆。回傳 -1 表示讀不了。
static int ep_nodeType(const void *node) {
    if (!node) return -1;
    return *(const int *)((const char *)node + kTypeOff);
}

// 遞迴數某節點底下的網頁(URL)總數：資料夾不計、遞迴進子資料夾、只數 URL。
static long ep_recUrlCount(const void *node) {
    if (!node) return 0;
    void **b = *(void ***)((const char *)node + kChildrenOff);
    void **e = *(void ***)((const char *)node + kChildrenOff + sizeof(void *));
    // 合理性檢查：begin/end 對齊、end>=begin、數量不離譜。
    if (!b || e < b) return 0;
    ptrdiff_t bytes = (const char *)e - (const char *)b;
    if (bytes % (ptrdiff_t)sizeof(void *) != 0) return 0;
    long count = bytes / (long)sizeof(void *);
    if (count < 0 || count > 100000) return 0;

    long n = 0;
    for (void **p = b; p < e; p++) {
        const void *child = *p;
        if (!child) continue;
        int t = ep_nodeType(child);
        if (t == kNodeTypeURL)         n++;
        else if (t == kNodeTypeFolder) n += ep_recUrlCount(child);
        // 其他型別（根節點類）理論上不會出現在資料夾底下，略過。
    }
    return n;
}

// ── 在資料夾 cell 上放 / 更新 (N) label ──────────────────────────────
@interface TableViewBookmarksFolderCell : UITableViewCell
@property (nonatomic, strong) UIView *containerView;
@property (nonatomic, strong) UIImageView *accessoryImageView;
@end

static void ep_applyCount(UITableViewCell *cell, BOOL show, long count) {
    if (![cell isKindOfClass:%c(TableViewBookmarksFolderCell)]) return;
    TableViewBookmarksFolderCell *fc = (TableViewBookmarksFolderCell *)cell;
    UIView *container = fc.containerView ?: fc.contentView;
    if (!container) return;

    UILabel *label = (UILabel *)[container viewWithTag:kEPLabelTag];
    if (!label) {
        if (!show) return; // 不需要顯示就別建
        label = [[UILabel alloc] init];
        label.tag = kEPLabelTag;
        label.translatesAutoresizingMaskIntoConstraints = NO;
        label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        label.adjustsFontForContentSizeCategory = YES;
        if (@available(iOS 13.0, *)) label.textColor = [UIColor secondaryLabelColor];
        else                        label.textColor = [UIColor grayColor];
        label.textAlignment = NSTextAlignmentRight;
        [label setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [container addSubview:label];

        UIView *accessory = fc.accessoryImageView;
        NSLayoutConstraint *trailing;
        if (accessory && accessory.superview == container) {
            trailing = [label.trailingAnchor constraintEqualToAnchor:accessory.leadingAnchor constant:-8.0];
        } else {
            trailing = [label.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-12.0];
        }
        [NSLayoutConstraint activateConstraints:@[
            trailing,
            [label.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
        ]];
    }

    if (show) {
        label.text = [NSString stringWithFormat:@"(%ld)", count];
        label.hidden = NO;
    } else {
        label.text = nil;
        label.hidden = YES; // 避免 cell 重用殘留
    }
}

// ── Hook：每一列的 model item 在此填 cell，且持有節點 ─────────────────
@interface BookmarksHomeNodeItem : NSObject
- (const void *)bookmarkNode;
@end

%hook BookmarksHomeNodeItem
- (void)configureCell:(UITableViewCell *)cell withStyler:(id)styler {
    %orig;

    const void *node = [self bookmarkNode];
    if (node && ep_nodeType(node) == kNodeTypeFolder) {
        ep_applyCount(cell, YES, ep_recUrlCount(node));
    } else {
        ep_applyCount(cell, NO, 0);
    }
}
%end
