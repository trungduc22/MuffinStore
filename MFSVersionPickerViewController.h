#import <UIKit/UIKit.h>

typedef void (^MFSVersionPickerCompletion)(NSDictionary *selectedVersion);

@interface MFSVersionPickerViewController : UITableViewController

@property (nonatomic, copy) MFSVersionPickerCompletion completionHandler;

- (instancetype)initWithAppTitle:(NSString *)appTitle
                        versions:(NSArray<NSDictionary *> *)versions
               respondingSources:(NSArray<NSString *> *)respondingSources
                      completion:(MFSVersionPickerCompletion)completion;

@end
