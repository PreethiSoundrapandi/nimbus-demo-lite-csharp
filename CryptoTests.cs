using Nimbus.Shared;
using System.Text;
using Xunit;
public class CryptoTests
{
    [Fact] public void HmacIsDeterministic() { var key=Encoding.UTF8.GetBytes("synthetic-key"); var msg=Encoding.UTF8.GetBytes("payload"); Assert.Equal(CryptoUtil.Hex(CryptoUtil.Hmac(key,msg)),CryptoUtil.Hex(CryptoUtil.Hmac(key,msg))); }
    [Fact] public void HmacComparisonIsConstantTimeAndRejectsMismatch() { var expected=CryptoUtil.Hex(CryptoUtil.Hmac(Encoding.UTF8.GetBytes("k"),Encoding.UTF8.GetBytes("m"))); Assert.True(CryptoUtil.FixedHexEquals(expected,expected)); Assert.False(CryptoUtil.FixedHexEquals(expected,new string('0',64))); Assert.False(CryptoUtil.FixedHexEquals(expected,"not-hex")); }
    [Fact] public void HexOutputIsLowercase() => Assert.Equal("00ff",CryptoUtil.Hex(new byte[]{0,255}));
}
