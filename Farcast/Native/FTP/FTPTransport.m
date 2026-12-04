#import "FTPTransport.h"
#import "../Transport/WireGuardSocket.h"
#import <arpa/inet.h>
#import <curl/curl.h>
#import <fcntl.h>
#import <sys/stat.h>

// libcurl keeps the original hostname for TLS. Every socket, including EPSV/PASV,
// is already connected to the authenticated lease when returned to libcurl.
static curl_socket_t tunnelSocket(void *context, curlsocktype purpose, struct curl_sockaddr *address) {
    FCFTPTransport *transport = (__bridge FCFTPTransport *)context;
    uint16_t port = ntohs(((struct sockaddr_in *)&address->addr)->sin_port);
    if (!port || purpose != CURLSOCKTYPE_IPCXN)
        return CURL_SOCKET_BAD;
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0)
        return CURL_SOCKET_BAD;
    struct sockaddr_in local = {.sin_len = sizeof(local),
                                .sin_family = AF_INET,
                                .sin_port = htons(transport.tunnelPort),
                                .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    NSString *failure = nil;
    if (connect(fd, (struct sockaddr *)&local, sizeof(local)) || !FCWireGuardAuthenticatePort(
                                                                     fd, transport.tunnelToken, port,
                                                                     ^BOOL {
                                                                       return !transport.progress(0, 0);
                                                                     },
                                                                     &failure)) {
        close(fd);
        return CURL_SOCKET_BAD;
    }
    return fd;
}
static int connectedSocket(void *context, curl_socket_t socket, curlsocktype purpose) {
    return CURL_SOCKOPT_ALREADY_CONNECTED;
}

static size_t readUpload(char *bytes, size_t size, size_t count, void *context) {
    FILE *file = context;
    size_t length = fread(bytes, 1, size * count, file);
    return ferror(file) ? CURL_READFUNC_ABORT : length;
}

static size_t collect(char *bytes, size_t size, size_t count, void *context) {
    NSMutableData *data = (__bridge NSMutableData *)context;
    if (data.length + size * count > 32 * 1024 * 1024)
        return 0;
    [data appendBytes:bytes length:size * count];
    return size * count;
}
static int report(void *context, curl_off_t total, curl_off_t received, curl_off_t length, curl_off_t sent) {
    FCFTPTransport *transport = (__bridge FCFTPTransport *)context;
    return transport.progress(received + sent, total + length) ? 0 : 1;
}
@implementation FCFTPTransport {
    CURL *_handle;
    NSString *_base, *_username, *_password;
    BOOL _secure;
}
- (instancetype)initWithHost:(NSString *)host
                        port:(NSInteger)port
                      secure:(BOOL)secure
                    username:(NSString *)username
                    password:(NSString *)password {
    if ((self = [super init])) {
        static dispatch_once_t once;
        dispatch_once(&once, ^{
          curl_global_init(CURL_GLOBAL_DEFAULT);
        });
        _handle = curl_easy_init();
        NSString *address = [host containsString:@":"] ? [NSString stringWithFormat:@"[%@]", host] : host;
        _base =
            [NSString stringWithFormat:@"%@://%@:%ld/", secure && port == 990 ? @"ftps" : @"ftp", address, (long)port];
        _username = [username copy];
        _password = [password copy];
        _secure = secure;
    }
    return self;
}
- (void)dealloc {
    // Closing an idle FTP connection can wait for a server QUIT response.
    CURL *handle = _handle;
    if (handle) {
        curl_easy_reset(handle);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
          curl_easy_cleanup(handle);
        });
    }
}
- (NSData *)perform:(NSString *)path
            listing:(NSString *)listing
           commands:(NSArray<NSString *> *)commands
             upload:(NSString *)upload
           download:(NSString *)download
              error:(NSError **)error {
    _response = 0;
    if (!_handle) {
        *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:ENOMEM userInfo:nil];
        return nil;
    }
    curl_easy_reset(_handle);
    NSMutableData *data = [NSMutableData data];
    NSCharacterSet *allowed = [NSCharacterSet
        characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~/"];
    NSString *url = [_base stringByAppendingString:[path stringByAddingPercentEncodingWithAllowedCharacters:allowed]];
    FILE *file = NULL;
    struct curl_slist *quotes = NULL, *resolve = NULL;
    CURLcode status = CURLE_OK;
    // Fail closed if the system library cannot apply a requested option.
#define SET(option, value)                                                                                             \
    do {                                                                                                               \
        status = curl_easy_setopt(_handle, option, value);                                                             \
        if (status != CURLE_OK)                                                                                        \
            goto done;                                                                                                 \
    } while (0)
    SET(CURLOPT_URL, url.UTF8String);
    SET(CURLOPT_PROXY, "");
    if (self.tunnelPort || self.tunnelToken) {
        // Bind DNS to loopback for every port. Only the helper resolves the target.
        resolve = curl_slist_append(NULL, "::127.0.0.1:");
        if (!resolve) {
            status = CURLE_OUT_OF_MEMORY;
            goto done;
        }
        SET(CURLOPT_CONNECT_TO, resolve);
        SET(CURLOPT_OPENSOCKETFUNCTION, tunnelSocket);
        SET(CURLOPT_OPENSOCKETDATA, (__bridge void *)self);
        SET(CURLOPT_SOCKOPTFUNCTION, connectedSocket);
    }
    SET(CURLOPT_USERNAME, _username.UTF8String);
    SET(CURLOPT_PASSWORD, _password.UTF8String);
    SET(CURLOPT_USE_SSL, (long)(_secure ? CURLUSESSL_ALL : CURLUSESSL_NONE));
    SET(CURLOPT_FTPSSLAUTH, (long)CURLFTPAUTH_TLS);
    SET(CURLOPT_FTP_SKIP_PASV_IP, 1L);
    SET(CURLOPT_NOSIGNAL, 1L);
    SET(CURLOPT_CONNECTTIMEOUT, 20L);
    SET(CURLOPT_FTP_RESPONSE_TIMEOUT, 30L);
    SET(CURLOPT_LOW_SPEED_LIMIT, 1L);
    SET(CURLOPT_LOW_SPEED_TIME, 60L);
    SET(CURLOPT_NOPROGRESS, 0L);
    SET(CURLOPT_XFERINFOFUNCTION, report);
    SET(CURLOPT_XFERINFODATA, (__bridge void *)self);
    if (!download) {
        SET(CURLOPT_WRITEFUNCTION, collect);
        SET(CURLOPT_WRITEDATA, (__bridge void *)data);
    }
    if (upload || download) {
        int fd = open((upload ?: download).fileSystemRepresentation,
                      (upload ? O_RDONLY : O_WRONLY | O_CREAT | O_EXCL) | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK, 0600);
        struct stat info;
        if (fd < 0 || fstat(fd, &info) || !S_ISREG(info.st_mode) || !(file = fdopen(fd, upload ? "rb" : "wb"))) {
            int reason = errno ?: EINVAL;
            if (fd >= 0)
                close(fd);
            *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:reason userInfo:nil];
            return nil;
        }
        if (upload) {
            SET(CURLOPT_UPLOAD, 1L);
            SET(CURLOPT_READFUNCTION, readUpload);
            SET(CURLOPT_READDATA, file);
            SET(CURLOPT_INFILESIZE_LARGE, (curl_off_t)info.st_size);
        } else {
            SET(CURLOPT_WRITEDATA, file);
        }
    } else if (listing) {
        SET(CURLOPT_CUSTOMREQUEST, listing.UTF8String);
    } else {
        SET(CURLOPT_NOBODY, 1L);
        for (NSString *command in commands) {
            struct curl_slist *next = curl_slist_append(quotes, command.UTF8String);
            if (!next) {
                status = CURLE_OUT_OF_MEMORY;
                goto done;
            }
            quotes = next;
        }
        SET(CURLOPT_QUOTE, quotes);
    }
    status = curl_easy_perform(_handle);
    long code;
    curl_easy_getinfo(_handle, CURLINFO_RESPONSE_CODE, &code);
    _response = code;
    char *home = NULL;
    curl_easy_getinfo(_handle, CURLINFO_FTP_ENTRY_PATH, &home);
    if (home)
        _home = [NSString stringWithUTF8String:home];
done:
    curl_easy_reset(_handle);
    curl_slist_free_all(resolve);
    curl_slist_free_all(quotes);
    if (file && fclose(file) && status == CURLE_OK)
        status = CURLE_WRITE_ERROR;
    if (status == CURLE_OK)
        return data;
    NSString *message = [NSString stringWithFormat:@"FTP (%ld) — %s", (long)_response, curl_easy_strerror(status)];
    *error = [NSError errorWithDomain:@"Farcast.FTP" code:status userInfo:@{NSLocalizedDescriptionKey : message}];
    return nil;
}
@end
